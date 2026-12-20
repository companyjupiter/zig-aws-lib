"""Exercise bounded response streaming on a local HTTP server."""
from collections import Counter
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time

HERE = Path(__file__).resolve().parent
LIMIT = 8 * 1024 * 1024
CHUNK = b'x' * 8192

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        path = self.path
        self.server.counts[path] += 1
        try:
            if path == "/chunks":
                self.send_response(200)
                self.send_header("Transfer-Encoding", "chunked")
                self.end_headers()
                for item in (b'AAA', b'BBB', b'CCC'):
                    self.wfile.write(b'3\r\n' + item + b'\r\n')
                    self.wfile.flush()
                self.wfile.write(b'0\r\n\r\n')
                return
            if path == "/chunk-truncated":
                self.send_response(200)
                self.send_header("Transfer-Encoding", "chunked")
                self.end_headers()
                self.wfile.write(b'2000\r\n' + CHUNK + b'\r\n1000\r\nx')
                self.wfile.flush()
                self.connection.shutdown(socket.SHUT_RDWR)
                return
            length = {"/exact": LIMIT, "/over": LIMIT + 1, "/stream": LIMIT, "/custom": LIMIT + 1, "/stream-over": LIMIT + 1,
                      "/truncated": 16000, "/truncated-buffered": 16000, "/stalled": 16000, "/writer-fail": 16384, "/error-small": 2, "/error": 12}[path]
            self.send_response(503 if path in ("/error-small", "/error") else 200)
            self.send_header("Content-Length", str(length))
            self.end_headers()
            if path in ("/truncated", "/truncated-buffered"):
                self.wfile.write(b'x' * 9000)
                self.wfile.flush()
                self.connection.shutdown(socket.SHUT_RDWR)
                return
            if path == "/stalled":
                self.wfile.write(CHUNK)
                self.wfile.flush()
                time.sleep(1)
                return
            while length:
                chunk = CHUNK[:min(length, len(CHUNK))]
                self.wfile.write(chunk)
                length -= len(chunk)
        except (BrokenPipeError, ConnectionResetError):
            pass


def replace(path, old, new):
    source = path.read_text()
    if source.count(old) != 1:
        sys.exit("Stale streaming mutation: " + old)
    path.write_text(source.replace(old, new))


def check(mutation):
    with tempfile.TemporaryDirectory() as directory:
        base = Path(directory)
        shutil.copytree(HERE.parents[1] / "src", base / "src")
        path = base / "src/core/client.zig"
        if mutation == "replay":
            replace(path, "if (output_started) return err;", "if (false and output_started) return err;")
        elif mutation == "error-limit":
            replace(path, "@min(input.error_limit, std.math.maxInt(usize) - 1)", "@min(input.response_limit, std.math.maxInt(usize) - 1)")
        elif mutation == "buffer":
            replace(path, "const count = try streamBody(reader, writer, input.response_limit, output_started);", "_ = output_started; reply.body = try reader.allocRemaining(a, .limited(input.response_limit)); try writer.writeAll(reply.body); const count = reply.body.len;")
        elif mutation == "chunk-truncated":
            replace(path, "const n = try reader.readSliceShort(chunk);", "const n = reader.readSliceShort(chunk) catch 0;")
        elif mutation == "buffered-truncated":
            replace(path, "reply.body = try reader.allocRemaining(a, .limited(@min(input.response_limit, std.math.maxInt(usize) - 1)));\n                    if (declared) |length| if (reply.body.len != length) return error.UnexpectedEndOfStream;", "reply.body = try reader.allocRemaining(a, .limited(@min(input.response_limit, std.math.maxInt(usize) - 1)));")
        elif mutation == "stream-errors":
            replace(path, "const reader = response.reader(&buf);\n            if (reply.status == expected)", "const reader = response.reader(&buf);\n            if (reply.status == expected or input.response_writer != null)")
        with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
            server.counts = Counter()
            (base / "options.zig").write_text(f"pub const loopback=true; pub const port:u16={server.server_port};")
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                result = subprocess.run([sys.argv[1], "run", "--dep", "aws", "--dep", "transport", f"-Mroot={HERE / 'streaming.zig'}", "--dep", "transport", "-Maws=src/root.zig", "-Mtransport=options.zig"], cwd=base, capture_output=True, text=True, timeout=90)
            finally:
                server.shutdown()
            expected = Counter({p: 1 for p in ("/exact", "/over", "/truncated-buffered", "/stream", "/custom", "/chunks", "/stream-over", "/truncated", "/chunk-truncated", "/stalled", "/writer-fail", "/error-small", "/error")})
            if not mutation and (result.returncode or server.counts != expected):
                sys.exit(f"Streaming fixture failed: {server.counts}\n{result.stderr}")
            errors = {"replay": "StreamReplay", "error-limit": "Aws", "buffer": "OutOfMemory", "chunk-truncated": "ChunkTruncationMissed", "buffered-truncated": "BufferedTruncationMissed", "stream-errors": "ErrorBodyStreamed"}
            if mutation and (not result.returncode or "error: " + errors[mutation] not in result.stderr):
                sys.exit(f"Streaming mutation not detected: {mutation} {server.counts}\n{result.stderr}")

for mutation in (None, "replay", "error-limit", "buffer", "chunk-truncated", "buffered-truncated", "stream-errors"):
    check(mutation)
    print("PASS streaming", mutation or "baseline", flush=True)
