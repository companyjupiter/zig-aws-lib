"""Verify typed requests, their match with the service modules, compile errors and an action mutation."""
from concurrent.futures import ThreadPoolExecutor
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
import json
import re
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

FUNCTION = {"FunctionName": "demo", "FunctionArn": "arn:aws:lambda:us-east-1:123456789012:function:demo", "MemorySize": 128}
STS = "<{0}Response><{0}Result>{1}</{0}Result></{0}Response>".format
KEYS = "<AccessKeyId>ASIA</AccessKeyId><SecretAccessKey>s</SecretAccessKey><SessionToken>token</SessionToken><Expiration>2099-01-01T00:00:00Z</Expiration>"
# Method, path, part of the body, reply and its headers. Each request is sent typed, then through its service module.
PAIRS = [
    ("PUT", "/a%20b.txt", "hello", "", {}),
    ("GET", "/a%20b.txt", "", "hello", {}),
    ("HEAD", "/a%20b.txt", "", "", {"x-amz-checksum-sha256": "c2hh", "x-amz-checksum-type": "FULL_OBJECT"}),
    ("GET", "/?encoding-type=url&list-type=2&prefix=a", "", "<ListBucketResult><Name>example-bucket</Name><Prefix>a</Prefix><EncodingType>url</EncodingType><KeyCount>1</KeyCount><IsTruncated>false</IsTruncated><Contents><Key>a%20b.txt</Key><Size>5</Size></Contents></ListBucketResult>", {}),
    ("DELETE", "/a%20b.txt", "", "", {}),
    ("POST", "/", "Action=GetCallerIdentity", STS("GetCallerIdentity", "<Account>123456789012</Account><Arn>arn</Arn><UserId>id</UserId>"), {}),
    ("POST", "/", "ExternalId=x", STS("AssumeRole", f"<Credentials>{KEYS}</Credentials>"), {}),
    ("POST", "/2015-03-31/functions/demo/invocations?Qualifier=live", '{"n":1}', '{"errorMessage":"boom"}', {"X-Amz-Function-Error": "Unhandled", "X-Amz-Log-Result": "bG9n"}),
    ("GET", "/2015-03-31/functions/demo/configuration", "", json.dumps(FUNCTION), {}),
    ("GET", "/2015-03-31/functions/?MaxItems=5", "", json.dumps({"Functions": [FUNCTION], "NextMarker": "next"}), {}),
]


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass
    def pair(self):
        body = self.rfile.read(int(self.headers.get("Content-Length") or 0)).decode()
        index = len(self.server.pairs)
        # Only the date and the signature may differ between the two requests.
        headers = {k.lower(): v for k, v in self.headers.items() if k.lower() != "x-amz-date"}
        headers["authorization"] = re.sub(r"/\d{8}/|Signature=\w+", "", headers["authorization"])
        self.server.pairs.append((self.command, self.path, body, headers))
        method, path, part, reply, extra = PAIRS[min(index // 2, len(PAIRS) - 1)]
        valid = (method, path) == (self.command, self.path) and part in body
        self.send_response((204 if method == "DELETE" else 200) if valid else 400)
        for name, value in extra.items():
            self.send_header(name, value)
        self.send_header("Content-Length", str(len(reply)))
        self.end_headers()
        if method != "HEAD":
            self.wfile.write(reply.encode())
    do_GET = do_PUT = do_HEAD = do_DELETE = pair
    def do_POST(self):
        if "X-Amz-Target" not in self.headers:
            return self.pair()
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
        ('const x: aws.typed.Request(.s3_get) = .{ .bucket = "x" }; _ = x;', 'missing struct field: key'),
        ('const x: aws.typed.Request(.s3_put) = .{ .bucket = "x", .key = "x", .bytes = "x", .options = .{ .onc = true } }; _ = x;', "no field named 'onc'"),
        ('const x: aws.typed.Response(.s3_list) = &.{.{ .key = "x", .size = "5" }}; _ = x;', "expected type 'u64'"),
        ('const x: aws.typed.Request(.sts_assume_role) = .{ .arn = "x" }; _ = x;', 'missing struct field: session_name'),
        ('const x: aws.typed.Request(.lambda_invoke) = .{ .FunctionName = "x", .Payload = "{}", .options = .{ .InvocationType = .Async } }; _ = x;', "no member named 'Async'"),
        ('const x: aws.typed.Request(.lambda_list) = .{ .MaxItems = "5" }; _ = x;', "expected type 'u16'"),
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
            server.calls, server.pairs = [], []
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
            else:
                sent = server.pairs
                if [(m, p) for m, p, *_ in sent] != [case[:2] for case in PAIRS for _ in range(2)]:
                    sys.exit(f"Wrong typed requests: {[r[:2] for r in sent]}")
                for typed, direct in zip(sent[::2], sent[1::2]):
                    if typed != direct:
                        sys.exit(f"Typed request differs from the service module\n{typed}\n{direct}")

for mutation in (False, True):
    check(mutation)
print("Typed calls passed and match the service modules; compile errors and action mutation detected")
