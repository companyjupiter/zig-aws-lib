"""Verify atomic S3 downloads and cleanup with a local HTTP fixture."""
import base64
from collections import Counter
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import hashlib
import os
from pathlib import Path
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time

HERE = Path(__file__).resolve().parent
LARGE = b'x' * (9 * 1024 * 1024 + 31)
DATA = {"large": LARGE, "empty": b"", "explicit": b"trusted", "corrupt": b"broken", "missing": b"missing", "composite": b"composite", "malformed": b"bad", "small": b"small", "partial": b'x' * 16000, "slow": b'x' * 16000, "cancel": b'x' * 16000}

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_GET(self):
        name = self.path.lstrip("/")
        self.server.counts[name] += 1
        if self.headers.get("x-amz-checksum-mode") != "ENABLED" or name not in DATA:
            self.send_error(400)
            return
        body = DATA[name]
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        if name not in ("missing", "explicit"):
            digest = hashlib.sha256(b"different" if name == "corrupt" else body).digest()
            self.send_header("x-amz-checksum-sha256", "bad" if name == "malformed" else base64.b64encode(digest).decode())
            self.send_header("x-amz-checksum-type", "COMPOSITE" if name == "composite" else "FULL_OBJECT")
        self.end_headers()
        try:
            if name == "partial":
                self.wfile.write(body[:9000])
                self.wfile.flush()
                self.connection.shutdown(socket.SHUT_RDWR)
            elif name in ("slow", "cancel"):
                self.wfile.write(body[:8192])
                self.wfile.flush()
                time.sleep(1)
            else:
                for offset in range(0, len(body), 8192):
                    self.wfile.write(body[offset:offset + 8192])
        except (BrokenPipeError, ConnectionResetError):
            pass


def replace(path, before, after):
    text = path.read_text()
    if text.count(before) != 1:
        sys.exit("Stale download mutation: " + before)
    path.write_text(text.replace(before, after))


def check(mutation):
    with tempfile.TemporaryDirectory() as directory:
        base = Path(directory)
        shutil.copytree(HERE.parents[1] / "src", base / "src")
        (base / "out").mkdir()
        client = base / "src/core/client.zig"
        bucket = base / "src/services/s3/bucket.zig"
        if mutation == "checksum":
            replace(bucket, "if (!eq(u8, &actual, &expected))", "if (false and !eq(u8, &actual, &expected))")
        elif mutation == "existing":
            replace(bucket, "http.io;\n        var temporary = try dir.createFileAtomic(io, destination, .{})",
                    "http.io;\n        var temporary = try dir.createFileAtomic(io, destination, .{ .replace = true })")
            replace(bucket, "try temporary.link(io);\n        return bytes;", "try temporary.replace(io);\n        return bytes;")
        elif mutation == "header":
            replace(client, "method == .HEAD or (method == .GET and reply.status == expected)", "method == .HEAD")
        with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
            server.counts = Counter()
            (base / "options.zig").write_text(f"pub const loopback=true; pub const port:u16={server.server_port};")
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                exe = base / "download-check"
                compile_result = subprocess.run([sys.argv[1], "build-exe", "--dep", "aws", "--dep", "transport", f"-Mroot={HERE / 'download.zig'}", "--dep", "transport", "-Maws=src/root.zig", "-Mtransport=options.zig", f"-femit-bin={exe}"], cwd=base, text=True, capture_output=True, timeout=150)
                if compile_result.returncode:
                    sys.exit("Download fixture compile failed\n" + compile_result.stderr)
                result = subprocess.run([exe], cwd=base, text=True, capture_output=True, timeout=90)
                expected_errors = {"checksum": "ExpectedChecksumMismatch", "existing": "ExistingDestinationOverwritten", "header": "MissingChecksum"}
                if mutation:
                    if not result.returncode or "error: " + expected_errors[mutation] not in result.stderr:
                        sys.exit(f"Download mutation not detected: {mutation}\n{result.stderr}")
                    return
                if result.returncode:
                    sys.exit("Download fixture failed\n" + result.stderr)
                files = {p.name for p in (base / "out").iterdir()}
                if files != {"large.bin", "empty.bin", "explicit.bin", "existing.bin"}:
                    sys.exit(f"Temporary or partial files remain: {files}")
                if (base / "out/large.bin").read_bytes() != LARGE or (base / "out/empty.bin").read_bytes() != b"" or (base / "out/explicit.bin").read_bytes() != b"trusted" or (base / "out/existing.bin").read_bytes() != b"preserve":
                    sys.exit("Verified download content mismatch")
                expected = Counter(large=2, empty=1, explicit=1, corrupt=1, missing=1, composite=1, malformed=1, partial=1, small=1, slow=1, cancel=1)
                if server.counts != expected:
                    sys.exit(f"Unexpected requests: {server.counts}")
                if os.name == "posix":
                    import resource
                    def limit_file_size():
                        signal.signal(signal.SIGXFSZ, signal.SIG_IGN)
                        resource.setrlimit(resource.RLIMIT_FSIZE, (4096, 4096))
                    disk = subprocess.run([exe, "disk-failure"], cwd=base, text=True, capture_output=True, timeout=60, preexec_fn=limit_file_size, restore_signals=False)
                    if disk.returncode or {p.name for p in (base / "out").iterdir()} != files:
                        sys.exit("Disk error or cleanup check failed\n" + disk.stderr)
            finally:
                server.shutdown()

for mutation in (None, "checksum", "existing", "header"):
    check(mutation)
    print("PASS verified download", mutation or "baseline", flush=True)
