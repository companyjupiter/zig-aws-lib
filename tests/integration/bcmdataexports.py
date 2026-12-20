"""Check Data Exports requests and responses against a local HTTP fixture."""
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
import json
import shutil
import subprocess
import sys
import tempfile
import threading

HERE = Path(__file__).resolve().parent

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def do_POST(self):
        request = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        target = self.headers.get("X-Amz-Target")
        auth = self.headers.get("Authorization", "")
        self.server.calls.append((target, request))
        valid = (self.headers.get("Host") == "bcm-data-exports.us-east-1.api.aws"
                 and "/us-east-1/bcm-data-exports/aws4_request" in auth)
        if target == "AWSBillingAndCostManagementDataExports.ListTables":
            if request == {"MaxResults": 1}:
                payload = {"Tables": [{"TableName": "CUR"}], "NextToken": "next"}
            elif request == {"MaxResults": 1, "NextToken": "next"}:
                payload = {"Tables": [{"TableName": "FOCUS"}]}
            elif request == {"NextToken": "cycle"}:
                payload = {"Tables": [], "NextToken": "cycle"}
            else:
                valid, payload = False, {}
        elif target == "AWSBillingAndCostManagementDataExports.GetTable" and request == {"TableName": "CUR", "TableProperties": {"TIME_GRANULARITY": "DAILY"}}:
            payload = {"TableName": "CUR", "Schema": [{"Name": "cost", "Type": "decimal", "Description": "cost"}], "TableProperties": {"TIME_GRANULARITY": "DAILY"}}
        else:
            valid, payload = False, {}
        body = json.dumps(payload).encode()
        self.send_response(200 if valid else 400)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)


def check(mutate):
    with tempfile.TemporaryDirectory() as directory:
        base = Path(directory)
        shutil.copytree(HERE.parents[1] / "src", base / "src")
        if mutate:
            path = base / "src/services/bcmdataexports/root.zig"
            source = path.read_text()
            old = "c.json(a, .BcmDataExportsGetTable, options, TableSchema)"
            if source.count(old) != 1:
                sys.exit("stale Data Exports action mutation")
            path.write_text(source.replace(old, "c.json(a, .BcmDataExportsListTables, options, TableSchema)"))
        with HTTPServer(("127.0.0.1", 0), Handler) as server:
            server.calls = []
            (base / "options.zig").write_text(f"pub const loopback=true; pub const port:u16={server.server_port};")
            thread = threading.Thread(target=server.serve_forever, daemon=True)
            thread.start()
            try:
                result = subprocess.run([sys.argv[1], "run", "--dep", "aws", "--dep", "transport", f"-Mroot={HERE / 'bcmdataexports.zig'}", "--dep", "transport", "-Maws=src/root.zig", "-Mtransport=options.zig"], cwd=base, capture_output=True, text=True, timeout=150)
            finally:
                server.shutdown()
            if len(server.calls) != 4 or (not mutate and result.returncode) or (mutate and (not result.returncode or "error: Aws" not in result.stderr)):
                sys.exit(f"Data Exports fixture failed after {len(server.calls)} requests\n{result.stderr}")

for mutant in (False, True):
    check(mutant)
print("Data Exports request and schema checks passed; action mutation detected")
