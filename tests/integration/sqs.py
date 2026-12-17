"""Exercise all SQS calls on loopback, including a mutant that swaps the receipt field."""
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
import json
import shutil
import subprocess
import sys
import tempfile
import threading

HERE = Path(__file__).resolve().parent
HOST = "sqs.us-east-1.amazonaws.com"
URL = f"https://{HOST}/123456789012/jobs"
RECEIPT = {"QueueUrl": URL, "ReceiptHandle": "handle"}
CASES = [
    ("GetQueueUrl", {"QueueName": "jobs"}, {"QueueUrl": URL}),
    ("ListQueues", {"MaxResults": 1}, {"QueueUrls": [URL]}),
    ("GetQueueAttributes", {"QueueUrl": URL, "AttributeNames": ["VisibilityTimeout"]},
     {"Attributes": {"VisibilityTimeout": "30"}}),
    ("SendMessage", {"QueueUrl": URL, "MessageBody": "demo"},
     {"MessageId": "id", "MD5OfMessageBody": "digest"}),
    ("ReceiveMessage", {"QueueUrl": URL, "MaxNumberOfMessages": 1, "WaitTimeSeconds": 10},
     {"Messages": [{"MessageId": "id", "ReceiptHandle": "handle", "Body": "demo", "MD5OfBody": "digest"}]}),
    ("ChangeMessageVisibility", {**RECEIPT, "VisibilityTimeout": 60}, None),
    ("DeleteMessage", RECEIPT, None),
]


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        op, expected, reply = CASES[len(self.server.calls)]
        auth = self.headers.get("Authorization", "")
        if (self.path != "/" or self.headers.get("Host") != HOST
                or self.headers.get("X-Amz-Target") != "AmazonSQS." + op
                or self.headers.get("Content-Type") != "application/x-amz-json-1.0"
                or "/us-east-1/sqs/aws4_request" not in auth or "x-amz-target" not in auth):
            self.send_error(400)
            return
        self.server.calls.append(body)
        payload = b"" if reply is None else json.dumps(reply).encode()
        self.send_response(200 if body == expected else 400)
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)


def check(tmp, mutated):
    shutil.copytree(HERE.parents[1] / "src", tmp / "src")
    if mutated:
        service = tmp / "src/services/sqs/root.zig"
        old = ".ReceiptHandle = receipt }, void)"
        if service.read_text().count(old) != 1:
            sys.exit("Stale DeleteMessage mutation")
        service.write_text(service.read_text().replace(old, ".MessageId = receipt }, void)"))
    with HTTPServer(("127.0.0.1", 0), Handler) as server:
        server.calls = []
        (tmp / "options.zig").write_text(
            f"pub const loopback = true; pub const port: u16 = {server.server_port};")
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            result = subprocess.run([
                sys.argv[1], "run", "--dep", "aws", "--dep", "transport", f"-Mroot={HERE / 'sqs.zig'}",
                "--dep", "transport", "-Maws=src/root.zig", "-Mtransport=options.zig",
            ], cwd=tmp, text=True, capture_output=True, timeout=150)
        finally:
            server.shutdown()
        expected = [body for _, body, _ in CASES]
        if mutated:
            expected[-1] = {"QueueUrl": URL, "MessageId": "handle"}
        if server.calls != expected or (result.returncode != 0) != mutated or (mutated and "error: Aws" not in result.stderr):
            sys.exit(f"SQS check failed after {len(server.calls)} requests\n{result.stderr}")


for mutated in (False, True):
    with tempfile.TemporaryDirectory() as directory:
        check(Path(directory), mutated)
print("SQS loopback passed, DeleteMessage mutation detected")
