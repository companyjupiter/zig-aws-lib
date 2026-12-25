"""Run accepted, rejected and canceled requests in parallel on loopback HTTP."""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import json
import os
import shutil
import subprocess
import sys
import tempfile
import threading
import time
from urllib.parse import urlsplit

HERE = Path(__file__).resolve().parent
LIMIT = 4
ROUNDS = int(os.environ.get("CONCURRENCY_ROUNDS", "5"))
# Zig applies this to one module at a time, so both modules need it.
FLAGS = ["-fsanitize-thread"] if os.environ.get("CONCURRENCY_TSAN") else []


class Server(ThreadingHTTPServer):
    request_queue_size = 64
    daemon_threads = True

    def __init__(self):
        super().__init__(("127.0.0.1", 0), Handler)
        self.lock = threading.Lock()
        self.connections = self.active = self.peak = 0
        self.slow = threading.Semaphore(0)
        self.held = 0
        self.stopping = threading.Event()


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    disable_nagle_algorithm = True

    def log_message(self, *args):
        pass

    def setup(self):
        super().setup()
        self.counted = False

    def reply(self, code, name, payload):
        body = json.dumps(payload).encode()
        self.send_response(code)
        self.send_header("Content-Length", str(len(body)))
        self.send_header("x-amzn-requestid", name)
        self.end_headers()
        self.wfile.write(body)

    def s3(self, code, body):
        self.send_response(code)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body.encode())

    def do_PUT(self):
        key = urlsplit(self.path).path[1:]
        body = self.rfile.read(int(self.headers["Content-Length"])).decode()
        if body != key or f"uploadId={key}" not in self.path:
            return self.s3(400, "<Error><Code>MixedUpload</Code></Error>")
        if key.startswith("denied"):
            return self.s3(403, f"<Error><Code>{key}</Code></Error>")
        self.send_response(200)
        self.send_header("ETag", key)
        self.send_header("Content-Length", "0")
        self.end_headers()

    def do_DELETE(self):
        self.s3(403, "<Error><Code>AccessDenied</Code></Error>")

    def do_POST(self):
        key = urlsplit(self.path).path[1:]
        if key:
            self.rfile.read(int(self.headers["Content-Length"]))
            if "uploads" in self.path:
                return self.s3(200, f"<InitiateMultipartUploadResult><UploadId>{key}</UploadId></InitiateMultipartUploadResult>")
            return self.s3(200, f"<CompleteMultipartUploadResult><ETag>{key}</ETag></CompleteMultipartUploadResult>")
        name = json.loads(self.rfile.read(int(self.headers["Content-Length"])))["QueueName"]
        server = self.server
        if name.startswith("held-"):
            while server.held < int(name[5:]):
                if not server.slow.acquire(timeout=20):
                    return self.reply(400, name, {"__type": "RequestsNotReceived"})
                server.held += 1
            return self.reply(200, name, {"QueueUrl": name})
        if name == "slow":
            server.slow.release()
            server.stopping.wait(30)
            self.close_connection = True
            return
        with server.lock:
            # Canceled requests close their connections, so only these count toward reuse.
            if not self.counted:
                self.counted = True
                server.connections += 1
            server.active += 1
            server.peak = max(server.peak, server.active)
        time.sleep(0.002)
        with server.lock:
            server.active -= 1
        if name == "keys" and "Credential=FIRST/" in self.headers["Authorization"]:
            self.reply(400, name, {"__type": "ExpiredToken"})
        elif name.startswith("reject"):
            self.reply(400, name, {"__type": name})
        elif name.startswith("busy"):
            self.reply(503, name, {"__type": name})
        else:
            self.reply(200, name, {"QueueUrl": name})


def check(case):
    with tempfile.TemporaryDirectory() as directory:
        base = Path(directory)
        shutil.copytree(HERE.parents[1] / "src", base / "src")
        change = {
            "limit": ("try slots.wait(c.http.io);", ""),
            "reuse": ("const http = &c.root().http;", "const http = &c.http;"),
            "refresh": ("if (!eq(u8, &current, &(c.signed_keys orelse return))) return;", "_ = current;"),
            "race": ("        try owner.key_lock.lock(c.http.io);\n        defer owner.key_lock.unlock(c.http.io);\n        const owned", "        const owned"),
        }.get(case)
        if change:
            path = base / "src/core/client.zig"
            source = path.read_text()
            if source.count(change[0]) != 1:
                sys.exit("Stale concurrency mutation: " + case)
            path.write_text(source.replace(*change))
        with Server() as server:
            (base / "options.zig").write_text(
                f"pub const loopback=true; pub const port:u16={server.server_port}; pub const rounds:usize={ROUNDS}; "
                f"pub const early_deinit={'true' if case == 'deinit' else 'false'};")
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                result = subprocess.run([sys.argv[1], "run", *FLAGS, "--dep", "aws", "--dep", "transport",
                                         f"-Mroot={HERE / 'concurrency.zig'}", *FLAGS, "--dep", "transport",
                                         "-Maws=src/root.zig", "-Mtransport=options.zig"],
                                        cwd=base, text=True, capture_output=True, timeout=600)
            finally:
                server.stopping.set()
                server.shutdown()
            # One wave before the canceled requests and one connection after them.
            reused = server.connections <= LIMIT + 1
            print(f"  peak={server.peak} connections={server.connections} exit={result.returncode}")
            detected = {
                None: not result.returncode and "ThreadSanitizer" not in result.stderr and server.peak == LIMIT and reused,
                "limit": server.peak > LIMIT,
                "reuse": not reused,
                "refresh": "error: RepeatedRefresh" in result.stderr,
                "race": "ThreadSanitizer: data race" in result.stderr,
                "deinit": result.returncode != 0 and "reached unreachable code" in result.stderr and "in deinit" in result.stderr,
            }[case]
            if not detected:
                sys.exit(f"Concurrency failure {case or 'baseline'}: peak={server.peak} connections={server.connections}\n{result.stderr}")


for case in (None, "limit", "reuse", "refresh", "deinit", *(["race"] if FLAGS else [])):
    check(case)
    print("PASS concurrency", case or "baseline", flush=True)
