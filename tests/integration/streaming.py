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
RANGES = {
    "/range": "bytes 2-4/20", "/range-eof": "bytes 2-3/4",
    "/range-ignored": None, "/range-missing": None,
    "/range-duplicate": "bytes 2-4/20", "/range-overflow": "bytes 2-4/18446744073709551616",
    "/range-other": "bytes 3-4/20", "/range-short": "bytes 2-3/20",
    "/range-total": "bytes 2-4/4", "/range-malformed": "bytes 2-4/2_0",
    "/range-mismatch": "bytes 2-4/20", "/range-over": "bytes 2-4/20",
    "/full-request": "bytes 2-4/20",
}

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        path = self.path
        self.server.counts[path] += 1
        try:
            if path in RANGES:
                if path != "/full-request":
                    assert self.headers.get_all("Range") == ["bytes=2-4"]
                    assert ";range;" in self.headers["Authorization"].split("SignedHeaders=")[1].split(",")[0]
                else:
                    assert not self.headers.get("Range")
                body = {"/range-other": b"de", "/range-eof": b"cd", "/range-short": b"cd", "/range-mismatch": b"cd", "/range-over": b"cdef"}.get(path, b"cde")
                self.send_response(200 if path == "/range-ignored" else 206)
                if RANGES[path]:
                    self.send_header("Content-Range", RANGES[path])
                if path == "/range-duplicate":
                    self.send_header("content-range", RANGES[path])
                self.send_header("Content-Length", str(len(body)))
                self.end_headers()
                self.wfile.write(body)
                return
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
        if mutation == "range":
            replace(base / "src/services/s3/bucket.zig", "r.first != first or ", "")
        elif mutation == "replay":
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
            expected.update(RANGES.keys())
            if not mutation and (result.returncode or server.counts != expected):
                sys.exit(f"Streaming fixture failed: {server.counts}\n{result.stderr}")
            errors = {"replay": "BadChunkTruncation", "error-limit": "Aws", "buffer": "OutOfMemory", "chunk-truncated": "ChunkTruncationMissed", "buffered-truncated": "BufferedTruncationMissed", "stream-errors": "ErrorBodyStreamed"}
            errors["range"] = "BadRangeAccepted"
            if mutation and (not result.returncode or "error: " + errors[mutation] not in result.stderr):
                sys.exit(f"Streaming mutation not detected: {mutation} {server.counts}\n{result.stderr}")

for mutation in (None, "range", "replay", "error-limit", "buffer", "chunk-truncated", "buffered-truncated", "stream-errors"):
    check(mutation)
    print("PASS streaming", mutation or "baseline", flush=True)
