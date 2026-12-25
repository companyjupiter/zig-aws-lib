"""Check waiting for DynamoDB tables and EC2 instances with a local HTTP fixture."""
from collections import Counter
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import json
import subprocess
import sys
import tempfile
import threading
from urllib.parse import parse_qs

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
MISSING = "ResourceNotFoundException"
# States by table name, one per request. The last one repeats. "hang" never answers.
TABLES = {
    "created": [MISSING, "CREATING", "ACTIVE"],
    "deleted": ["ACTIVE", "DELETING", MISSING],
    "leaving": ["CREATING", "DELETING"],
    "denied": ["CREATING", "AccessDeniedException"],
    "stuck": ["CREATING"],
    "slow": ["CREATING", "hang"],
    "canceled-asleep": ["CREATING"],
    "canceled-request": ["hang"],
}
INSTANCES = {
    "i-new": ["InvalidInstanceID.NotFound", "pending", "running"],
    "i-lost": ["pending", "terminated"],
    "i-gone": ["InvalidInstanceID.NotFound"],
}
REQUESTS = {"created": 4, "deleted": 3, "leaving": 2, "denied": 2, "slow": 2, "canceled-asleep": 1, "canceled-request": 1,
            "i-new": 3, "i-lost": 2, "i-gone": 1}


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def state(self, name, states):
        with self.server.lock:
            index = self.server.calls[name]
            self.server.calls[name] += 1
        state = states[min(index, len(states) - 1)]
        if state == "hang":
            self.server.done.wait(30)
        return state

    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"])).decode()
        if self.headers.get("X-Amz-Target") == "DynamoDB_20120810.DescribeTable":
            name = json.loads(body)["TableName"]
            state = self.state(name, TABLES[name])
            failed = state.endswith("Exception")
            reply = {"__type": state} if failed else {"Table": {"TableName": name, "TableStatus": state}}
            self.reply(400 if failed else 200, json.dumps(reply))
            return
        fields = {k: v[0] for k, v in parse_qs(body).items()}
        ids = [fields.get("InstanceId.1"), fields.get("InstanceId.2")]
        if fields != {"Action": "DescribeInstances", "Version": "2016-11-15", "InstanceId.1": ids[0], "InstanceId.2": "i-other"}:
            self.server.problems.append(fields)
        state = self.state(ids[0], INSTANCES[ids[0]])
        if state.startswith("Invalid"):
            self.reply(400, f"<Response><Errors><Error><Code>{state}</Code></Error></Errors></Response>")
            return
        items = "".join(f"<item><instanceId>{i}</instanceId><instanceState><name>{s}</name></instanceState></item>" for i, s in zip(ids, (state, "running")))
        self.reply(200, f"<DescribeInstancesResponse><reservationSet><item><instancesSet>{items}</instancesSet></item></reservationSet></DescribeInstancesResponse>")

    def reply(self, code, text):
        try:
            self.send_response(code)
            self.send_header("Content-Length", str(len(text)))
            self.end_headers()
            self.wfile.write(text.encode())
        except ConnectionError:
            self.close_connection = True


with tempfile.TemporaryDirectory() as directory, ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
    server.daemon_threads = True
    server.lock, server.calls, server.problems, server.done = threading.Lock(), Counter(), [], threading.Event()
    threading.Thread(target=server.serve_forever, daemon=True).start()
    options = Path(directory) / "options.zig"
    options.write_text(f"pub const loopback=true; pub const port:u16={server.server_port};")
    try:
        # Zig 0.17.1's Debug build can panic when a request is canceled.
        result = subprocess.run([sys.argv[1], "run", "-OReleaseSafe", "--dep", "aws", "--dep", "transport", f"-Mroot={HERE / 'waiters.zig'}",
                                 "--dep", "transport", f"-Maws={ROOT / 'src/root.zig'}", f"-Mtransport={options}"],
                                cwd=directory, text=True, capture_output=True, timeout=150)
    finally:
        server.done.set()
        server.shutdown()
    counts = {name: server.calls[name] for name in REQUESTS}
    if result.returncode or server.problems or counts != REQUESTS:
        sys.exit(f"Waiting failed: {counts} {server.problems}\n{result.stderr}")
print(result.stderr, end="")
