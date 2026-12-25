"""Check multipart upload requests, part retries, cleanup and memory with a local HTTP fixture."""
import base64
from concurrent.futures import ThreadPoolExecutor
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile
import threading
from urllib.parse import parse_qs, urlsplit

HERE = Path(__file__).resolve().parent
MIB = 1024 * 1024
SMALL = os.urandom(11 * MIB)
FILES = {"small.bin": SMALL, "large.bin": os.urandom(80 * MIB), "first.bin": SMALL[:5 * MIB], "empty.bin": b""}


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def reply(self, code, body=b"", **headers):
        self.send_response(code)
        if code != 204:
            self.send_header("Content-Length", str(len(body)))
        for name, value in headers.items():
            self.send_header(name, value)
        self.end_headers()
        self.wfile.write(body)

    def fail(self, code, name):
        self.reply(code, f"<Error><Code>{name}</Code></Error>".encode())

    def record(self, step):
        """Log the step and return the key and how often this exact step was seen."""
        key = urlsplit(self.path).path.lstrip("/")
        log = self.server.log.setdefault(key, [])
        log.append(step)
        return key, log.count(step)

    def do_POST(self):
        query = parse_qs(urlsplit(self.path).query, keep_blank_values=True)
        body = self.rfile.read(int(self.headers["Content-Length"]))
        if query == {"uploads": [""]}:
            key, _ = self.record("create")
            assert not body and self.headers["x-amz-checksum-algorithm"] == "SHA256"
            assert self.headers["x-amz-checksum-type"] == "COMPOSITE" and "if-none-match" not in self.headers
            self.server.headers[key] = {k.lower(): v for k, v in self.headers.items()}
            return self.reply(200, "<InitiateMultipartUploadResult><UploadId>"
                              f"id+/={key}</UploadId></InitiateMultipartUploadResult>".encode())
        key, seen = self.record("complete")
        assert query == {"uploadId": ["id+/=" + key]}
        stored = self.server.parts[key]
        listed = re.findall(rb"<Part><ChecksumSHA256>(.+?)</ChecksumSHA256><ETag>(.+?)</ETag><PartNumber>(\d+)</PartNumber></Part>", body)
        numbers = [int(n) for _, _, n in listed]
        assert numbers == list(range(1, len(stored) + 1)), numbers
        for digest, etag, number in listed:
            data = stored[int(number)]
            assert base64.b64decode(digest) == hashlib.sha256(data).digest()
            assert etag.decode() == f'"{key}&amp;{int(number)}"'
        if key == "broken" or (key == "late" and seen == 1):
            # S3 keeps the connection open with whitespace, then reports the failure.
            return self.reply(200, b'<?xml version="1.0" encoding="UTF-8"?>\n   \n<Error><Code>InternalError</Code>'
                              b"<Message>private</Message><RequestId>embedded</RequestId></Error>")
        self.server.done[key] = (b"".join(stored[n] for n in numbers), self.headers.get("If-None-Match"))
        self.reply(200, b'\n <CompleteMultipartUploadResult xmlns="http://s3.amazonaws.com/doc/2006-03-01/">'
                   b"<ETag>&quot;done&quot;</ETag></CompleteMultipartUploadResult>")

    def do_PUT(self):
        query = parse_qs(urlsplit(self.path).query)
        body = self.rfile.read(int(self.headers["Content-Length"]))
        number = int(query["partNumber"][0])
        key, seen = self.record(number)
        assert query["uploadId"] == ["id+/=" + key]
        digest = hashlib.sha256(body)
        assert base64.b64decode(self.headers["x-amz-checksum-sha256"]) == digest.digest()
        assert self.headers["x-amz-content-sha256"] == digest.hexdigest()
        if number == 2:
            if key in ("denied", "stuck", "gone", "interrupted"):
                return self.fail(403, "AccessDenied")
            if key == "cancel" or (key == "flaky" and seen == 1):
                return self.fail(503, "SlowDown")
            if key == "flaky" and seen == 2:
                self.close_connection = True
                self.connection.shutdown(2)
                return
        self.server.parts.setdefault(key, {})[number] = body
        self.reply(200, ETag=f'"{key}&{number}"')

    def do_DELETE(self):
        key, seen = self.record("abort")
        assert parse_qs(urlsplit(self.path).query) == {"uploadId": ["id+/=" + key]}
        if key == "stuck":
            return self.fail(500, "InternalError")
        if key == "gone":
            return self.fail(404, "NoSuchUpload")
        if key == "interrupted" and seen == 1:
            return self.fail(503, "SlowDown")
        self.reply(204)


def replace(path, before, after):
    text = path.read_text()
    if text.count(before) != 1:
        sys.exit("Stale multipart mutation: " + before)
    path.write_text(text.replace(before, after))


MUTATIONS = {
    # name: (file, original, broken, expected error)
    "abort": ("bucket", "if (!b.discard(key, id)) if", "if (false) if", None),
    "protection": ("bucket", "swapCancelProtection(.blocked);\n        defer _ = c.http.io.swap", "swapCancelProtection(.unblocked);\n        defer _ = c.http.io.swap", None),
    "details": ("bucket", "c.last_aws_error = detail;", "_ = detail;", "MissingErrorDetails"),
    "leftover": ("bucket", "out.* = id;", "_ = out;", "MissingLeftover"),
    "memory": ("bucket", "_ = scratch.reset(.retain_capacity);", "_ = try scratch.allocator().alloc(u8, buffer.len);", "MemoryGrowsWithFile"),
    "embedded": ("client", "try embeddedError(attempt_arena.allocator(), reply.body)", "false", "InvalidResponse"),
    "retry": ("operations", ".{ .id = .UploadPart, .method = .PUT, .retry = true }", ".{ .id = .UploadPart, .method = .PUT }", "Aws"),
}
FULL = ["create", 1, 2, 3, "complete"]
FAILED = ["create", 1, 2, "abort"]
EXPECTED = {
    "small": FULL * 2,
    "large": ["create", *range(1, 17), "complete"],
    "empty": ["create", 1, "complete"],
    "options": FULL,
    "flaky": ["create", 1, 2, 2, 2, 3, "complete"],
    "late": FULL + ["complete"],
    "broken": FULL + ["complete", "complete", "abort"],
    "denied": FAILED,
    "stuck": FAILED + ["abort", "abort"],
    "gone": FAILED,
    "cancel": FAILED,
    "interrupted": FAILED + ["abort"],
    "manual": ["create", 2, 1, "complete"],
}


def check(mutation, data):
    with tempfile.TemporaryDirectory() as directory:
        base = Path(directory)
        shutil.copytree(HERE.parents[1] / "src", base / "src")
        for file in data.iterdir():
            (base / file.name).symlink_to(file)
        if mutation:
            file, before, after, _ = MUTATIONS[mutation]
            path = {"bucket": "services/s3/bucket", "client": "core/client", "operations": "core/operations"}[file]
            replace(base / "src" / (path + ".zig"), before, after)
        with ThreadingHTTPServer(("127.0.0.1", 0), Handler) as server:
            server.log, server.parts, server.headers, server.done = {}, {}, {}, {}
            (base / "options.zig").write_text(f"pub const loopback=true; pub const port:u16={server.server_port};")
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                result = subprocess.run([sys.argv[1], "run", "--dep", "aws", "--dep", "transport",
                                         f"-Mroot={HERE / 'multipart.zig'}", "--dep", "transport",
                                         "-Maws=src/root.zig", "-Mtransport=options.zig"],
                                        cwd=base, text=True, capture_output=True, timeout=180)
            finally:
                server.shutdown()
            if mutation:
                error = MUTATIONS[mutation][3]
                missed = server.log == EXPECTED if error is None else not result.returncode or "error: " + error not in result.stderr
                if missed or "error: " not in result.stderr and error:
                    sys.exit(f"Multipart mutation not detected: {mutation}\n{server.log}\n{result.stderr}")
                return
            if result.returncode or server.log != EXPECTED:
                sys.exit(f"Multipart fixture failed: {server.log}\n{result.stderr}")
            expected = {"small": SMALL, "large": FILES["large.bin"], "empty": b"", "options": SMALL, "flaky": SMALL,
                        "late": SMALL, "manual": FILES["first.bin"] + b"tail"}
            if {k: v[0] for k, v in server.done.items()} != expected:
                sys.exit("Uploaded bytes differ")
            if {k for k, v in server.done.items() if v[1] == "*"} != {"options"}:
                sys.exit("Unexpected write-once header")
            sent = server.headers["options"]
            if (sent["x-amz-server-side-encryption"], sent["x-amz-server-side-encryption-aws-kms-key-id"], sent["x-amz-meta-mtime"]) != ("aws:kms", "alias/demo", "123"):
                sys.exit(f"Upload options not sent: {sent}")
            if "x-amz-server-side-encryption" in server.headers["small"] or "x-amz-meta-mtime" in server.headers["small"]:
                sys.exit("Unrequested upload options sent")


with tempfile.TemporaryDirectory() as shared, ThreadPoolExecutor(max_workers=4) as pool:
    data = Path(shared)
    for name, content in FILES.items():
        (data / name).write_bytes(content)
    with open(data / "huge.bin", "wb") as huge:
        huge.truncate(10_000 * 5 * MIB + 1)
    cases = (None, *MUTATIONS)
    for mutation, _ in zip(cases, pool.map(lambda case: check(case, data), cases)):
        print("PASS multipart", mutation or "baseline", flush=True)
