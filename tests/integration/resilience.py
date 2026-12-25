"""Check real HTTP attempts, cyclic pagination, polling lifetimes and cancellation on localhost."""
from collections import Counter
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import json
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time
from urllib.parse import parse_qs, urlsplit

HERE = Path(__file__).resolve().parent


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def reply(self, code, payload):
        self.send_response(code)
        self.send_header("Content-Length", str(len(payload)))
        self.send_header("x-amzn-requestid", "fixture-request")
        self.send_header("x-amz-id-2", "fixture-extended")
        self.end_headers()
        self.wfile.write(payload)

    def do_GET(self):
        tokens = self.server.tokens
        tokens.append(parse_qs(urlsplit(self.path).query).get("continuation-token", [""])[0])
        if len(tokens) > 3:
            return self.reply(400, b"")
        token = ("A", "B", "A")[len(tokens) - 1]
        self.reply(200, ("<ListBucketResult><EncodingType>url</EncodingType><KeyCount>0</KeyCount>"
                         "<IsTruncated>true</IsTruncated><NextContinuationToken>"
                         f"{token}</NextContinuationToken></ListBucketResult>").encode())

    def do_POST(self):
        data = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        name = data.get("QueueName", self.headers["X-Amz-Target"].split(".")[-1])
        self.server.counts[name] += 1
        if name in ("provider", "providerFail"):
            self.server.auth[name].append(self.headers.get("Authorization", ""))
            if name == "provider" and self.server.counts[name] == 2:
                return self.reply(200, b'{"QueueUrl":"jobs"}')
            return self.reply(503, b"{}")
        if name == "slow":
            time.sleep(3)
            return
        if name == "redirect":
            return self.reply(304, b"")
        if name == "disconnect":
            if self.server.counts[name] == 1:
                self.close_connection = True
                self.connection.shutdown(2)
                return
            return self.reply(200, b'{"QueueUrl":"jobs"}')
        if name == "reset":
            if self.server.counts[name] == 1:
                # Closing with zero linger sends RST. A plain shutdown sends FIN.
                self.close_connection = True
                self.connection.setsockopt(socket.SOL_SOCKET, socket.SO_LINGER, struct.pack("ii", 1, 0))
                self.rfile.close()
                self.connection.close()
                return
            return self.reply(200, b'{"QueueUrl":"jobs"}')
        if name == "SendMessage":
            self.close_connection = True
            self.connection.shutdown(2)
            return
        if name == "recover503":
            if self.server.counts[name] == 1:
                return self.reply(503, b"{}")
            return self.reply(200, b'{"QueueUrl":"jobs"}')
        if name == "largeFailure":
            if self.server.counts[name] == 1:
                return self.reply(503, b" " * 32768)
            return self.reply(200, b'{"QueueUrl":"jobs"}')
        if name == "recover":
            if self.server.counts[name] == 1:
                return self.reply(429, b"{}")
            return self.reply(200, b'{"QueueUrl":"jobs"}')
        if name == "ReceiveMessage":
            return self.reply(200, b'{"Messages":[]}')
        self.reply(503, b"{}")


def replace(path, before, after):
    source = path.read_text()
    if source.count(before) != 1:
        sys.exit(f"Stale resilience fixture in {path}: {before}")
    path.write_text(source.replace(before, after))


def run(tmp, mutation):
    src = tmp / "src"
    shutil.copytree(HERE.parents[1] / "src", src)
    client = src / "core/client.zig"
    if mutation == "attempts":
        replace(client, "@max(1, c.retry_policy.max_attempts)", "@min(2, @max(1, c.retry_policy.max_attempts))")
    elif mutation == "provider":
        replace(client, "const owned = try c.resolveOwned(a, now);", 'const owned = try OwnedKeys.copy(a, c.credentials orelse .{ .access_key = "TEST", .secret = "fixture" });')
    elif mutation == "attempt-memory":
        replace(client, "c.bounded(Signed.run, .{ c, attempt_a,", "c.bounded(Signed.run, .{ c, blk: { _ = attempt_a; break :blk a; },")
    elif mutation == "deadline":
        replace(client, ".clock = .awake }), error.AwsTimeout);\n    }\n\n    /// Runs", ".clock = .awake }), error.Aws);\n    }\n\n    /// Runs")
    elif mutation == "cycle":
        replace(src / "services/s3/bucket.zig", "return error.InvalidNextToken;\n            next = token;",
                "return objects.items;\n            next = token;")
    elif mutation == "leak":
        replace(src / "services/sqs/root.zig", "defer arena.deinit();\n    const a = arena.allocator();\n    const batch",
                "const a = arena.allocator();\n    const batch")
    with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
        server.counts = Counter()
        server.auth = {"provider": [], "providerFail": []}
        server.tokens = []
        (tmp / "options.zig").write_text(f"pub const loopback=true; pub const port:u16={server.server_port};")
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            result = subprocess.run([sys.argv[1], "run", "--dep", "aws", "--dep", "transport",
                                     f"-Mroot={HERE / 'resilience.zig'}", "--dep", "transport",
                                     "-Maws=src/root.zig", "-Mtransport=options.zig"],
                                    cwd=tmp, capture_output=True, text=True, timeout=150)
        finally:
            server.shutdown()
        if mutation in ("deadline", "cycle", "leak", "provider", "attempt-memory"):
            expected = {"deadline": "WrongDeadlineError", "cycle": "CycleMissed", "leak": "PollLeak", "provider": "ProviderNotRefreshed", "attempt-memory": "OutOfMemory"}[mutation]
            if result.returncode and "error: " + expected in result.stderr:
                return
        else:
            expected = Counter(busy=2 if mutation else 3, limited=2, budget=1, redirect=1, recover=2, recover503=2, largeFailure=2, disconnect=2, reset=2, provider=2, providerFail=1, SendMessage=1, DeleteMessage=1, ReceiveMessage=32, slow=1)
            signatures = server.auth["provider"]
            if (not result.returncode and server.counts == expected and server.tokens == ["", "A", "B"]
                    and len(signatures) == 2 and "Credential=FIRST/" in signatures[0]
                    and "Credential=SECOND/" in signatures[1] and signatures[0] != signatures[1]):
                return
        sys.exit(f"Resilience failure {mutation}: {server.counts} {server.tokens}\n{result.stderr}")


for case in (None, "attempts", "deadline", "cycle", "leak", "provider", "attempt-memory"):
    with tempfile.TemporaryDirectory() as directory:
        run(Path(directory), case)
    print("PASS resilience", case or "baseline", flush=True)
