"""Verify Cost Explorer, Translate, Identity Center, SQS and Lambda HTTP contracts with fixed responses."""
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
import base64
import hashlib
import json
from urllib.parse import parse_qs
import shutil
import subprocess
import sys
import tempfile
import threading

HERE = Path(__file__).resolve().parent
HOST = "sqs.us-east-1.amazonaws.com"
URL = f"https://{HOST}/123456789012/jobs"
RECEIPT = {"QueueUrl": URL, "ReceiptHandle": "handle"}
PERIOD = {"Start": "2026-01-01", "End": "2026-01-02"}
INSTANCE = "arn:aws:sso:::instance/ssoins-0123456789abcdef"
PERMISSION = "arn:aws:sso:::permissionSet/ssoins-0123456789abcdef/ps-0123456789abcdef"
KEY = {"InstanceArn": INSTANCE, "PermissionSetArn": PERMISSION}
DETAIL = {"PermissionSet": {"Name": "zig-demo", "PermissionSetArn": PERMISSION}}
MACHINE = {"stateMachineArn": "arn:aws:states:us-east-1:123456789012:stateMachine:demo"}
EXECUTION = {"executionArn": "arn:aws:states:us-east-1:123456789012:execution:demo:run"}
DEFINITION = {"name": "demo", "roleArn": "arn:aws:iam::123456789012:role/demo", "definition": "{}"}
STATES = [
    ("CreateStateMachine", DEFINITION, MACHINE),
    ("DescribeStateMachine", MACHINE, {**MACHINE, **DEFINITION}),
    ("StartExecution", {**MACHINE, "input": "{}"}, EXECUTION),
    ("DescribeExecution", EXECUTION, {**EXECUTION, **MACHINE, "status": "RUNNING"}),
    ("DeleteStateMachine", MACHINE, {}),
]
CASES = [
    ("GetCostAndUsage", {"TimePeriod": PERIOD, "Metrics": ["UnblendedCost"], "Granularity": "DAILY"},
     {"ResultsByTime": [{"TimePeriod": PERIOD, "Total": {"UnblendedCost": {"Amount": "0.01230", "Unit": "USD"}}}]}),
    ("ListLanguages", {"DisplayLanguageCode": "en", "MaxResults": 1},
     {"Languages": [{"LanguageCode": "ko", "LanguageName": "Korean"}], "NextToken": "next"}),
    ("CreatePermissionSet", {"InstanceArn": INSTANCE, "Name": "zig-demo"}, DETAIL),
    ("DescribePermissionSet", KEY, DETAIL),
    ("ListPermissionSets", {"InstanceArn": INSTANCE}, {"PermissionSets": [PERMISSION]}),
    ("DeletePermissionSet", KEY, {}),
    *STATES,
    ("DescribeStream", {"StreamName": "stream-A"},
     {"StreamDescription": {"StreamName": "stream-A", "StreamStatus": "ACTIVE",
                            "Shards": [{"ShardId": "shard-A"}], "HasMoreShards": True}}),
    ("DescribeStream", {"StreamName": "stream-A", "ExclusiveStartShardId": "shard-A", "Limit": 1},
     {"StreamDescription": {"StreamName": "stream-A", "StreamStatus": "ACTIVE",
                            "Shards": [{"ShardId": "shard-B"}], "HasMoreShards": False}}),
    ("GetQueueUrl", {"QueueName": "jobs"}, {"QueueUrl": URL}),
    ("ListQueues", {"QueueNamePrefix": "jobs", "MaxResults": 1},
     {"QueueUrls": [URL], "NextToken": "more"}),
    ("ListQueues", {"QueueNamePrefix": "jobs", "MaxResults": 1, "NextToken": "more"},
     {"QueueUrls": [URL + "-dlq"]}),
    ("GetQueueAttributes", {"QueueUrl": URL, "AttributeNames": ["VisibilityTimeout"]},
     {"Attributes": {"VisibilityTimeout": "30"}}),
    ("SendMessage", {"QueueUrl": URL, "MessageBody": "demo"},
     {"MessageId": "id", "MD5OfMessageBody": "digest"}),
    ("ReceiveMessage", {"QueueUrl": URL, "MaxNumberOfMessages": 1, "WaitTimeSeconds": 10},
     {"Messages": [{"MessageId": "id", "ReceiptHandle": "handle", "Body": "demo", "MD5OfBody": "digest"}]}),
    ("ChangeMessageVisibility", {**RECEIPT, "VisibilityTimeout": 60}, None),
    ("DeleteMessage", RECEIPT, None),
]

FUNCTIONS = "/2015-03-31/functions/"
# Path, invocation type, log type, body, status, headers, response. Lambda limits the log to 4 KB.
INVOCATIONS = [
    (FUNCTIONS + "arn%3Aaws%3Alambda%3Aus-east-1%3A123456789012%3Afunction%3Ademo/invocations?Qualifier=%24LATEST",
     "RequestResponse", "None", b'{ "n":1.0 }', 200, {"X-Amz-Executed-Version": "$LATEST"}, b'{ "n":1.0 }\n'),
    (FUNCTIONS + "demo/invocations", "RequestResponse", "Tail", b"{}", 200,
     {"X-Amz-Function-Error": "Unhandled", "X-Amz-Executed-Version": "3",
      "X-Amz-Log-Result": base64.b64encode(b"x" * 4096).decode()}, b'{"errorMessage":"boom"}'),
    (FUNCTIONS + "demo/invocations", "Event", "None", b"{}", 202, {}, b""),
    (FUNCTIONS + "demo/invocations", "DryRun", "None", b"", 204, {}, b""),
    (FUNCTIONS + "demo/invocations", "RequestResponse", "None", b"{}", 500, {"X-Amzn-ErrorType": "ServiceException"}, b"{}"),
]


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *args):
        pass

    def metadata(self, status, body=b""):
        self.send_response(status)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_PUT(self):
        assert self.path == "/latest/api/token"
        assert self.headers["X-aws-ec2-metadata-token-ttl-seconds"] == "21600"
        assert self.headers["Content-Length"] == "0"
        self.server.sessions += 1
        if self.server.sessions == 5:
            return self.metadata(403)
        return self.metadata(200, f"session{self.server.sessions}".encode())

    def do_GET(self):
        if self.path.startswith("/federation/"):
            assert self.path == "/federation/credentials?account_id=123456789012&role_name=Read%2BOnly"
            self.server.sso_gets += 1
            token = self.headers["x-amz-sso_bearer_token"]
            assert token == ("private-old" if self.server.sso_gets == 1 else "private-new")
            return self.metadata(200, json.dumps(dict(roleCredentials=dict(
                accessKeyId="SSO1", secretAccessKey="private", sessionToken="demo",
                expiration=4000000000000))).encode())

        if self.path.startswith("/latest/"):
            self.server.imds_gets += 1
            assert self.headers["X-aws-ec2-metadata-token"] == f"session{self.server.sessions}"
            base = "/latest/meta-data/iam/security-credentials/"
            if self.path == base:
                return self.metadata(200, b"demo\n")
            assert self.path == base + "demo"
            self.server.keys += 1
            if self.server.keys in (3, 5, 6):
                return self.metadata(401)
            key = f"K{self.server.sessions}N{self.server.keys}"
            return self.metadata(200, json.dumps(dict(AccessKeyId=key, SecretAccessKey="fixture",
                Token="temporary", Expiration="2099-01-01T00:00:00Z")).encode())

        if self.path == "/redirect":
            self.send_response(302)
            self.send_header("Location", "/first")
            self.end_headers()
            return
        key = self.headers.get("Authorization")
        assert self.path == "/" + key
        body = json.dumps(dict(AccessKeyId=key, SecretAccessKey="fixture", Token="demo",
                               Expiration="2099-01-01T00:00:00Z")).encode()
        if key == "broken":
            body = b"{"
        if key == "large":
            body += b" " * 65536
        self.send_response(200)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def sts(self):
        fields = parse_qs(self.rfile.read(int(self.headers["Content-Length"])).decode())
        action = fields["Action"][0]
        index = self.server.sts_calls
        self.server.sts_calls += 1
        auth = self.headers.get("Authorization", "")
        if index < 4:
            if (action != "AssumeRoleWithWebIdentity" or auth or self.headers.get("X-Amz-Security-Token")
                    or fields.get("WebIdentityToken") != [("first+token", "rotated/token", "expired", "private")[index]]):
                self.send_error(400)
                return
        elif action != "AssumeRole" or ("Credential=" + ("BASE" if index == 4 else "KEY4") + "/") not in auth:
            self.send_error(400)
            return
        year = "2000" if index == 2 else "2099"
        payload = (f"<{action}Response><{action}Result><Credentials><AccessKeyId>KEY{index}</AccessKeyId>"
                   "<SecretAccessKey>fixture</SecretAccessKey><SessionToken>temporary</SessionToken>"
                   f"<Expiration>{year}-01-01T00:00:00Z</Expiration></Credentials></{action}Result></{action}Response>").encode()
        if index == 3:
            payload = b"<Error><Code>AccessDenied</Code><Message>private</Message></Error>"
        self.send_response(403 if index == 3 else 200)
        self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def invoke(self):
        body = self.rfile.read(int(self.headers["Content-Length"]))
        if self.server.invocations == len(INVOCATIONS):
            return self.send_error(400)
        path, kind, log, expected, status, headers, payload = INVOCATIONS[self.server.invocations]
        auth = self.headers.get("Authorization", "")
        if (self.path != path or body != expected or self.headers.get("X-Amz-Invocation-Type") != kind
                or self.headers.get("X-Amz-Log-Type") != log or self.headers.get("Content-Type") != "application/json"
                or self.headers.get("Host") != "lambda.us-east-1.amazonaws.com"
                or "/us-east-1/lambda/aws4_request" not in auth or "x-amz-invocation-type;x-amz-log-type" not in auth):
            return self.send_error(400)
        self.server.invocations += 1
        self.send_response(status)
        for name, value in headers.items():
            self.send_header(name, value)
        if status != 204:
            self.send_header("Content-Length", str(len(payload)))
        self.end_headers()
        self.wfile.write(payload)

    def do_POST(self):
        if self.path.startswith(FUNCTIONS):
            return self.invoke()
        if self.path == "/token":
            self.server.refreshes += 1
            data = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
            assert data == dict(clientId="demo", clientSecret="private", grantType="refresh_token",
                                refreshToken="private-rt" if self.server.refreshes == 1 else "rotated")
            if self.server.refreshes == 2:
                return self.metadata(503, b"private")
            if self.server.refreshes == 3:
                return self.metadata(400, b'{"error":"invalid_grant","error_description":"private"}')
            return self.metadata(200, b'{"accessToken":"private-new","expiresIn":100,"refreshToken":"rotated"}')

        if self.headers.get("Host") == "sts.us-east-1.amazonaws.com":
            return self.sts()
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        op, expected, reply = CASES[len(self.server.calls)]
        auth = self.headers.get("Authorization", "")
        ce = op == "GetCostAndUsage"
        host = "ce.us-east-1.amazonaws.com" if ce else HOST
        target = "AWSInsightsIndexService." if ce else "AmazonSQS."
        version = "1.1" if ce else "1.0"
        service = "ce" if ce else "sqs"
        if op == "ListLanguages":
            host, service = "translate.us-east-1.amazonaws.com", "translate"
            target, version = "AWSShineFrontendService_20170701.", "1.1"
        if op.endswith(("PermissionSet", "PermissionSets")):
            host, service = "sso.us-east-1.amazonaws.com", "sso"
            target, version = "SWBExternalService.", "1.1"
        if any(op == name for name, _, _ in STATES):
            host, service = "states.us-east-1.amazonaws.com", "states"
            target, version = "AWSStepFunctions.", "1.0"
        if op == "DescribeStream":
            host, service = "kinesis.us-east-1.amazonaws.com", "kinesis"
            target, version = "Kinesis_20131202.", "1.1"
        if (self.path != "/" or self.headers.get("Host") != host
                or self.headers.get("X-Amz-Target") != target + op
                or self.headers.get("Content-Type") != "application/x-amz-json-" + version
                or f"/us-east-1/{service}/aws4_request" not in auth or "x-amz-target" not in auth):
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
    if mutated == "cost":
        service = tmp / "src/services/costexplorer/root.zig"
        old = "Granularity: enum { DAILY, MONTHLY, HOURLY } = .DAILY"
        if service.read_text().count(old) != 1:
            sys.exit("Stale cost mutation")
        service.write_text(service.read_text().replace(old, old.replace("= .DAILY", "= .MONTHLY")))
    elif mutated == "languages":
        service = tmp / "src/services/translate/root.zig"
        old = ".ListLanguages, options, Languages"
        if service.read_text().count(old) != 1:
            sys.exit("Stale language mutation")
        service.write_text(service.read_text().replace(old, ".ListLanguages, .{ .MaxResults = options.MaxResults }, Languages"))
    elif mutated == "permission":
        service = tmp / "src/services/ssoadmin/root.zig"
        old = ".DeletePermissionSet, key, void"
        if service.read_text().count(old) != 1:
            sys.exit("Stale permission set mutation")
        service.write_text(service.read_text().replace(old, ".DeletePermissionSet, .{ .InstanceArn = key.InstanceArn }, void"))
    elif mutated == "receipt":
        service = tmp / "src/services/sqs/root.zig"
        old = ".ReceiptHandle = receipt }, void)"
        if service.read_text().count(old) != 1:
            sys.exit("Stale DeleteMessage mutation")
        service.write_text(service.read_text().replace(old, ".MessageId = receipt }, void)"))
    with HTTPServer(("127.0.0.1", 0), Handler) as server:
        server.sso_gets = server.refreshes = 0
        cache = tmp / ".aws/sso/cache"
        cache.mkdir(parents=True)
        start = "https://demo.awsapps.com/start"
        for profile in ["team", "legacy", "missing"]:
            content = "[default]\nsso_account_id=123456789012\nsso_role_name=Read+Only\n"
            if profile != "legacy":
                content += f"sso_session={profile}\n[sso-session {profile}]\n"
            (tmp / profile).write_text(content + f"sso_region=us-east-1\nsso_start_url={start}\n")
            if profile == "missing":
                continue
            filename = hashlib.sha1((start if profile == "legacy" else profile).encode()).hexdigest()
            (cache / (filename + ".json")).write_text(json.dumps(dict(accessToken="private-old",
                expiresAt="1970-01-01T00:01:00UTC", clientId="demo", clientSecret="private",
                registrationExpiresAt="2099-01-01T00:00:00Z", refreshToken="private-rt")))
        server.sessions = server.keys = server.imds_gets = 0
        server.calls = []
        server.sts_calls = server.invocations = 0
        (tmp / "options.zig").write_text(
            f"pub const loopback = true; pub const port: u16 = {server.server_port};")
        threading.Thread(target=server.serve_forever, daemon=True).start()
        try:
            result = subprocess.run([
                sys.argv[1], "run", "--dep", "aws", "--dep", "transport", f"-Mroot={HERE / 'loopback.zig'}",
                "--dep", "transport", "-Maws=src/root.zig", "-Mtransport=options.zig",
            ], cwd=tmp, text=True, capture_output=True, timeout=150)
        finally:
            server.shutdown()
        if not mutated and (server.sso_gets, server.refreshes) != (3, 3):
            sys.exit(f"SSO sequence failed {server.sso_gets}/{server.refreshes}: {result.stderr[:500]}")
        if not mutated and (server.sessions, server.imds_gets) != (5, 12):
            sys.exit(f"IMDS sequence failed {server.sessions}/{server.imds_gets}: {result.stderr[:500]}")
        if not mutated and server.invocations != len(INVOCATIONS):
            sys.exit(f"Lambda sequence failed {server.invocations}: {result.stderr[:500]}")
        expected = [body for _, body, _ in CASES]
        if mutated == "cost":
            expected = [{**expected[0], "Granularity": "MONTHLY"}]
        elif mutated == "languages":
            expected = [expected[0], {"MaxResults": 1}]
        elif mutated == "permission":
            expected = expected[:5] + [{"InstanceArn": INSTANCE}]
        elif mutated == "receipt":
            expected[-1] = {"QueueUrl": URL, "MessageId": "handle"}
        if not mutated and (server.sts_calls != 6 or "private" in result.stderr + result.stdout):
            sys.exit(f"Unexpected STS behavior after {server.sts_calls} calls: {result.stderr[:300]}")
        if server.calls != expected or (result.returncode != 0) != bool(mutated) or (mutated and "error: Aws" not in result.stderr):
            sys.exit(f"Loopback check failed after {len(server.calls)} requests\n{result.stderr}")


for mutated in (None, "cost", "languages", "permission", "receipt"):
    with tempfile.TemporaryDirectory() as directory:
        check(Path(directory), mutated)
print("Cost Explorer, Translate, Identity Center, SQS and Lambda passed, granularity, language, permission set and receipt mutations detected")
