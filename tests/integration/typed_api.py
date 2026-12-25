"""Verify typed DynamoDB/SQS JSON, compile errors and an action mutation."""
from concurrent.futures import ThreadPoolExecutor
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
import json
import shutil
import subprocess
import sys
import tempfile
import threading

HERE = Path(__file__).resolve().parent
KEY = {"pk": {"S": "demo"}}
ORDER = {"customer": {"S": "c1"}, "number": {"N": "7"}}
CONFLICT = {"__type": "com.amazonaws.dynamodb.v20120810#ConditionalCheckFailedException"}
EXISTS = lambda function: {"ConditionExpression": f"{function}(#key)", "ExpressionAttributeNames": {"#key": "customer"}}
CASES = [
    ("DynamoDB_20120810.GetItem", {"TableName": "Example", "Key": KEY, "ConsistentRead": True, "ReturnConsumedCapacity": "TOTAL"}, {"Item": KEY}),
    ("DynamoDB_20120810.PutItem", {"TableName": "Example", "Item": {**KEY, "n": {"N": "1.20"}}, "ReturnValues": "ALL_OLD"}, {}),
    ("DynamoDB_20120810.UpdateItem", {"TableName": "Example", "Key": KEY, "UpdateExpression": "SET n = :n", "ExpressionAttributeValues": {":n": {"N": "2"}}, "ReturnValues": "ALL_NEW"}, {"Attributes": {"n": {"N": "2"}}}),
    ("DynamoDB_20120810.DeleteItem", {"TableName": "Example", "Key": KEY, "ReturnValues": "ALL_OLD"}, {}),
    ("DynamoDB_20120810.GetItem", {"TableName": "Example", "Key": KEY}, {"Item": KEY}),
    ("DynamoDB_20120810.PutItem", {"TableName": "Orders", "Item": {"customer": {"S": "c1"}, "number": {"N": "7"}, "stage": {"S": "new"}, "note": {"NULL": True}}, **EXISTS("attribute_not_exists")}, {}),
    ("DynamoDB_20120810.PutItem", {"TableName": "Orders", "Item": {"customer": {"S": "c1"}, "number": {"N": "7"}, "stage": {"S": "done"}, "note": {"NULL": True}}, **EXISTS("attribute_not_exists")}, CONFLICT),
    ("DynamoDB_20120810.GetItem", {"TableName": "Orders", "Key": ORDER, "ConsistentRead": True}, {"Item": {**ORDER, "stage": {"S": "new"}, "other": {"BOOL": True}}}),
    ("DynamoDB_20120810.GetItem", {"TableName": "Orders", "Key": ORDER, "ConsistentRead": False}, {}),
    ("DynamoDB_20120810.UpdateItem", {"TableName": "Orders", "Key": ORDER, "UpdateExpression": "SET #1 = :1, #2 = :2", "ConditionExpression": "attribute_exists(#key) AND (attribute_not_exists(#0) OR #0 = :0)",
        "ExpressionAttributeNames": {"#key": "customer", "#0": "stage", "#1": "stage", "#2": "note"}, "ExpressionAttributeValues": {":0": {"S": "new"}, ":1": {"S": "done"}, ":2": {"S": "paid"}}}, {}),
    ("DynamoDB_20120810.UpdateItem", {"TableName": "Orders", "Key": ORDER, "UpdateExpression": "SET #0 = :0", "ConditionExpression": "attribute_exists(#key)",
        "ExpressionAttributeNames": {"#key": "customer", "#0": "note"}, "ExpressionAttributeValues": {":0": {"NULL": True}}}, CONFLICT),
    ("DynamoDB_20120810.DeleteItem", {"TableName": "Orders", "Key": ORDER, **EXISTS("attribute_exists")}, {}),
    ("DynamoDB_20120810.DeleteItem", {"TableName": "Orders", "Key": ORDER, "ConditionExpression": "attribute_exists(#key) AND #0 = :0",
        "ExpressionAttributeNames": {"#key": "customer", "#0": "stage"}, "ExpressionAttributeValues": {":0": {"S": "done"}}}, CONFLICT),
    ("DynamoDB_20120810.DeleteItem", {"TableName": "Orders", "Key": ORDER, **EXISTS("attribute_exists")}, {"__type": "AccessDeniedException"}),
    ("AmazonSQS.SendMessage", {"QueueUrl": "jobs", "MessageBody": "hello", "DelaySeconds": 0}, {"MessageId": "m1", "MD5OfMessageBody": "fixture"}),
    ("AmazonSQS.ReceiveMessage", {"QueueUrl": "jobs", "MaxNumberOfMessages": 1}, {"Messages": [{"MessageId": "m1", "ReceiptHandle": "r1", "Body": "hello", "MD5OfBody": "fixture"}]}),
    ("AmazonSQS.DeleteMessage", {"QueueUrl": "jobs", "ReceiptHandle": "r1"}, {}),
]

class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass
    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        index = len(self.server.calls)
        target = self.headers.get("X-Amz-Target")
        self.server.calls.append((target, body))
        valid = index < len(CASES) and (target, body) == CASES[index][:2]
        payload = json.dumps(CASES[index][2] if valid else {}).encode()
        self.send_response(200 if valid and "__type" not in CASES[index][2] else 400)
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)


def compile_fail(base):
    cases = [
        ('const x: aws.typed.Request(.dynamo_get) = .{ .TableName = "x", .Keey = .{} }; _ = x;', 'Keey'),
        ('const x: aws.typed.Request(.dynamo_get) = .{ .TableName = "x", .Key = .{}, .ConsistentRead = "yes" }; _ = x;', 'bool'),
        ('const x: aws.typed.Request(.dynamo_put) = .{ .TableName = "x", .Item = .{}, .ReturnValues = .UPDATED_NEW }; _ = x;', 'UPDATED_NEW'),
        ('const x: aws.typed.Response(.dynamo_get) = .{ .Attirbutes = null }; _ = x;', 'Attirbutes'),
    ]
    table = 'const T = struct { pk: []const u8, sk: u32, on: bool, note: ?[]const u8 = null }; const t: aws.dynamodb.TypedTable(T, .{ %s }) = undefined; const a: @import("std").mem.Allocator = undefined; %s'
    use = '_ = t.get(a, .{ .pk = "x", .sk = 1 }, .{}) catch {};'
    good = '.partition_key = "pk", .sort_key = "sk"'
    cases += [(table % case[:2], case[2]) for case in (
        ('.partition_key = "id"', use, 'No key field id'),
        ('.partition_key = "on"', use, 'The key field on must be'),
        ('.partition_key = "note"', use, 'The key field note must be'),
        ('.partition_key = "pk", .sort_key = "pk"', use, 'The sort key must differ'),
        (good, '_ = t.get(a, .{ .pk = "x" }, .{}) catch {};', 'missing struct field: sk'),
        (good, '_ = t.get(a, .{ .pk = "x", .sk = "1" }, .{}) catch {};', "expected type 'u32'"),
        (good, 't.update(a, .{ .pk = "x", .sk = 1 }, .{ .sk = 2 }, .{}) catch {};', 'The key field sk cannot be changed'),
        (good, 't.update(a, .{ .pk = "x", .sk = 1 }, .{}, .{}) catch {};', 'An update needs at least one change'),
        (good, 't.update(a, .{ .pk = "x", .sk = 1 }, .{ .onn = true }, .{}) catch {};', 'No field onn'),
        (good, 't.update(a, .{ .pk = "x", .sk = 1 }, .{ .on = 1 }, .{}) catch {};', "expected type 'bool'"),
        (good, 't.delete(a, .{ .pk = "x", .sk = 1 }, .{ .pk = "y" }) catch {};', 'already part of the condition'),
    )]
    def fails(job):
        index, (body, expected) = job
        source = base / f"bad-{index}.zig"
        source.write_text('const aws = @import("aws"); export fn entry() void { ' + body + ' }')
        result = subprocess.run([sys.argv[1], "build-obj", "-fno-emit-bin", "--dep", "aws", f"-Mroot={source}", "--dep", "transport", "-Maws=src/root.zig", "-Mtransport=options.zig"], cwd=base, text=True, capture_output=True, timeout=120)
        if result.returncode == 0 or expected not in result.stderr:
            return f"Expected compile failure containing {expected}\n{result.stderr}"
    with ThreadPoolExecutor(max_workers=4) as pool:
        if errors := list(filter(None, pool.map(fails, enumerate(cases)))):
            sys.exit("\n".join(errors))


def check(mutate):
    with tempfile.TemporaryDirectory() as directory:
        base = Path(directory)
        shutil.copytree(HERE.parents[1] / "src", base / "src")
        if mutate:
            path = base / "src/core/typed.zig"
            code = path.read_text()
            old = ".dynamo_get => c.json(a, .GetItem, input, Response(op)),"
            if code.count(old) != 1:
                sys.exit("Stale typed operation mutation")
            path.write_text(code.replace(old, ".dynamo_get => c.json(a, .PutItem, input, Response(op)),"))
        with HTTPServer(("127.0.0.1", 0), Handler) as server:
            server.calls = []
            (base / "options.zig").write_text(f"pub const loopback=true; pub const port:u16={server.server_port};")
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                if not mutate:
                    compile_fail(base)
                result = subprocess.run([sys.argv[1], "run", "--dep", "aws", "--dep", "transport", f"-Mroot={HERE / 'typed_api.zig'}", "--dep", "transport", "-Maws=src/root.zig", "-Mtransport=options.zig"], cwd=base, text=True, capture_output=True, timeout=150)
            finally:
                server.shutdown()
            if mutate:
                if not result.returncode or "error: Aws" not in result.stderr or len(server.calls) != 1:
                    sys.exit("Typed action mutation not detected\n" + result.stderr)
            elif result.returncode or len(server.calls) != len(CASES):
                sys.exit(f"Typed fixture failed after {len(server.calls)} requests\n{result.stderr}")

for mutation in (False, True):
    check(mutation)
print("Typed DynamoDB/SQS and legacy calls passed; compile errors and action mutation detected")
