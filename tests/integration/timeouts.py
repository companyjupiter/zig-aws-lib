"""Exercise deadlines, interrupted reads and cancellation on loopback HTTP."""
from collections import Counter
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import json
import select
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
from urllib.parse import parse_qs

HERE = Path(__file__).resolve().parent

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_PUT(self):
        self.server.counts["unread"] += 1
        time.sleep(1)

    def do_POST(self):
        raw = self.rfile.read(int(self.headers["Content-Length"]))
        if self.headers.get("Content-Type") == "application/x-www-form-urlencoded":
            assert parse_qs(raw.decode())["Action"] == ["AssumeRoleWithWebIdentity"]
            name = "web"
        else:
            name = json.loads(raw)["QueueName"]
        self.server.counts[name] += 1
        if name in ("headers", "total", "web"):
            time.sleep(1)
        elif name == "partial":
            self.send_response(200)
            self.send_header("Content-Length", "100")
            self.end_headers()
            try:
                self.wfile.write(b'{"Queue')
                self.wfile.flush()
                time.sleep(0.5)
                readable, _, _ = select.select([self.connection], [], [], 1)
                self.server.partial_closed = bool(readable) and self.connection.recv(1, socket.MSG_PEEK) == b""
            except OSError:
                self.server.partial_closed = True
            finally:
                self.server.partial_done.set()
            return
        payload = b'{}' if name in ("backoff", "cancel", "cancelTotal") else b'{"QueueUrl":"jobs"}'
        try:
            self.send_response(503 if name in ("backoff", "cancel", "cancelTotal") else 200)
            self.send_header("Content-Length", str(len(payload)))
            self.end_headers()
            self.wfile.write(payload)
        except OSError:
            pass


def check(mutation):
    with tempfile.TemporaryDirectory() as directory:
        base = Path(directory)
        shutil.copytree(HERE.parents[1] / "src", base / "src")
        if mutation:
            path = base / "src/core/client.zig"
            source = path.read_text()
            before, after = {
                "total": ("deadline_at, error.AwsDeadlineExceeded)", "deadline_at, error.AwsTimeout)"),
                "total-budget": ("durationMs(total), .clock = .awake", "durationMs(total + 1000), .clock = .awake"),
                "attempt": ("c.timeout_policy.attemptDuration(attemptLimit(op))", "durationMs(attemptLimit(op))"),
                "half-sent": ("errdefer if (req.connection) |conn| {", "errdefer if (if (expected == 206) req.connection else null) |conn| {"),
                "cancel": ("return err;\n        };\n        if (total == 0)", "return if (err == error.Canceled) error.Aws else err;\n        };\n        if (total == 0)"),
            }[mutation]
            if source.count(before) != 1:
                sys.exit("Stale timeout mutation: " + mutation)
            path.write_text(source.replace(before, after))
        with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
            server.counts = Counter()
            server.partial_done = threading.Event()
            server.partial_closed = False
            (base / "options.zig").write_text(f"pub const loopback=true; pub const port:u16={server.server_port};")
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                result = subprocess.run([sys.argv[1], "run", "--dep", "aws", "--dep", "transport", f"-Mroot={HERE / 'timeouts.zig'}", "--dep", "transport", "-Maws=src/root.zig", "-Mtransport=options.zig"], cwd=base, text=True, capture_output=True, timeout=60)
            finally:
                server.shutdown()
            expected = {"headers": 1, "partial": 1, "web": 1, "total": 1, "backoff": 1, "cancel": 1, "cancelTotal": 1, "healthy": 2, "unread": 1}
            if not mutation and (result.returncode or server.counts != expected or not server.partial_done.wait(2) or not server.partial_closed):
                sys.exit(f"Timeout fixture failed: {server.counts}, partial connection closed={server.partial_closed}\n{result.stderr}")
            expected_error = {"total": "AwsTimeout", "total-budget": "ProviderDeadlineMissed", "attempt": "ZeroAttemptMissed", "half-sent": "HalfSentConnectionReused", "cancel": "CancellationNotPropagated"}
            if mutation and (not result.returncode or "error: " + expected_error[mutation] not in result.stderr):
                sys.exit(f"Timeout mutation not detected: {mutation}\n{result.stderr}")

for mutation in (None, "total", "total-budget", "attempt", "half-sent", "cancel"):
    check(mutation)
    print("PASS timeout", mutation or "baseline", flush=True)
