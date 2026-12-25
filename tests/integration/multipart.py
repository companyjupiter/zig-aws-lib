"""Check multipart upload requests, part retries, cleanup and memory with a local HTTP fixture."""
import base64
from collections import Counter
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
WAVE = ("parallel", "default", "resent", "rejected", "silent", "held")  # Sent with four parts at once.


class Server(ThreadingHTTPServer):
    request_queue_size = 64
    daemon_threads = True

    def __init__(self):
        super().__init__(("127.0.0.1", 0), Handler)
        self.log, self.parts, self.headers, self.done = {}, {}, {}, {}
        self.changed = threading.Condition()
        self.arrived, self.active, self.peak = Counter(), Counter(), Counter()
        self.denied, self.problems = set(), []

    def wait(self, reason, ready, timeout=10):
        """Wait inside `with self.changed`. The first problem fails the case, so nothing waits after it."""
        if not self.changed.wait_for(lambda: self.problems or ready(), timeout):
            self.problems.append(reason)
            self.changed.notify_all()


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def reply(self, code, body=b"", **headers):
        self.send_response(code)
        if code != 204:
            self.send_header("Content-Length", str(len(body)))
        for name, value in headers.items():
            self.send_header(name.replace("_", "-"), value)
        self.end_headers()
        self.wfile.write(body)

    def fail(self, code, name, **headers):
        self.reply(code, f"<Error><Code>{name}</Code></Error>".encode(), **headers)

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

    def do_GET(self):
        with self.server.changed:
            self.server.wait("held parts never arrived", lambda: self.server.arrived["held"] == 4)
        self.reply(200)

    def do_PUT(self):
        server = self.server
        query = parse_qs(urlsplit(self.path).query)
        body = self.rfile.read(int(self.headers["Content-Length"]))
        number = int(query["partNumber"][0])
        key, seen = self.record(number)
        assert query["uploadId"] == ["id+/=" + key]
        digest = hashlib.sha256(body)
        assert base64.b64decode(self.headers["x-amz-checksum-sha256"]) == digest.digest()
        assert self.headers["x-amz-content-sha256"] == digest.hexdigest()
        group = key.split("-")[0]
        with server.changed:
            server.arrived[key] += 1
            server.active[group] += 1
            server.peak[group] = max(server.peak[group], server.active[group])
            server.changed.notify_all()
            if key in WAVE and number <= 4 and seen == 1:
                self.in_wave(key, number)
            error = self.part_error(key, number, seen)
            if not error and not self.close_connection:
                server.parts.setdefault(key, {})[number] = body
            server.active[group] -= 1
            server.changed.notify_all()
        if self.close_connection:
            return
        if error:
            return self.fail(*error, x_amz_request_id=key)
        self.reply(200, ETag=f'"{key}&{number}"')

    def in_wave(self, key, number):
        """Hold the first four parts of a parallel upload, and answer them in a fixed order."""
        server = self.server
        server.wait(f"{key}: parts are not sent in parallel", lambda: server.arrived[key] >= 4)
        if key == "held" or (key == "silent" and number == 4):
            self.close_connection = True
            server.changed.release()
            try:
                self.connection.settimeout(15)
                closed = not self.connection.recv(1)
            except ConnectionError:
                closed = True
            except TimeoutError:
                closed = False
            server.changed.acquire()
            if not closed:
                server.problems.append(f"{key}: part {number} was never canceled")
        elif key in ("rejected", "silent"):
            if number == 2:
                server.denied.add(key)
                server.changed.notify_all()
                return
            server.wait(f"{key}: part 2 is missing", lambda: key in server.denied)
            server.changed.wait_for(lambda: False, 0.3)  # Still busy after the client sees the failure.
        elif number == 1:
            server.wait(f"{key}: other parts wait for part 1", lambda: len(server.parts.get(key, ())) >= 3)

    def part_error(self, key, number, seen):
        if key == "resent" and number == 3 and seen == 1:
            return 503, "SlowDown"
        if number != 2:
            return None
        if key in ("denied", "stuck", "gone", "interrupted", "rejected", "silent"):
            return 403, "AccessDenied"
        if key == "cancel" or (key == "flaky" and seen == 1):
            return 503, "SlowDown"
        if key == "flaky" and seen == 2:
            self.close_connection = True
            self.connection.shutdown(2)
        return None

    def do_DELETE(self):
        key, seen = self.record("abort")
        assert parse_qs(urlsplit(self.path).query) == {"uploadId": ["id+/=" + key]}
        with self.server.changed:
            # A closed connection can be noticed a moment after the abort, a stored part cannot.
            if key in ("silent", "held"):
                self.server.wait(f"{key}: aborted before the parts ended", lambda: not self.server.active[key], 2)
            elif self.server.active[key]:
                self.server.problems.append(f"{key}: aborted before the parts ended")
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
    "memory": ("parallel", "_ = scratch.reset(.retain_capacity);", "_ = try scratch.allocator().alloc(u8, w.buffer.len);", "MemoryGrowsWithFile"),
    "parallel": ("bucket", "const tasks = try parallel.width(options.parallel, count);", "const tasks = try parallel.width(@min(options.parallel, 1), count);", None),
    "grace": ("parallel", ".fromSeconds(5)", ".fromSeconds(0)", None),
    "expiry": ("parallel", "if (event == .expired) break;", "if (event == .expired) continue;", None),
    "reason": ("parallel", "client.last_aws_error = w.client.last_aws_error;", "", "MissingErrorDetails"),
    "embedded": ("client", "try embeddedError(attempt_arena.allocator(), reply.body)", "false", "InvalidResponse"),
    "retry": ("operations", ".{ .id = .UploadPart, .method = .PUT, .retry = true }", ".{ .id = .UploadPart, .method = .PUT }", "Aws"),
}
FULL = ["create", 1, 2, 3, "complete"]
FAILED = ["create", 1, 2, "abort"]
STOPPED = ["create", 1, 2, 3, 4, "abort"]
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
    # Parallel parts arrive in any order, so these are compared after sorting.
    "parallel": ["create", *range(1, 17), "complete"],
    "default": ["create", *range(1, 11), "complete"],
    "resent": ["create", 1, 2, 3, 3, *range(4, 17), "complete"],
    "rejected": STOPPED,
    "silent": STOPPED,
    "held": STOPPED,
    "slots-1": FULL,
    "slots-2": FULL,
}


def failure(server):
    """The first difference between the recorded and the expected requests, if any."""
    if server.problems:
        return server.problems
    log = {k: [v[0], *sorted(v[1:-1]), v[-1]] if k in WAVE or k.startswith("slots") else v for k, v in server.log.items()}
    if log != EXPECTED:
        return {k: v for k, v in log.items() if EXPECTED.get(k) != v} or "missing uploads"
    peaks = {k: server.peak[k] for k in ("small", "parallel", "default", "resent", "slots")}
    if peaks != {"small": 1, "parallel": 4, "default": 4, "resent": 4, "slots": 1}:
        return peaks
    # Parts in progress were stored before the abort, not cut off.
    return None if sorted(server.parts["rejected"]) == [1, 3, 4] else "parts in progress were cut off"


def check(mutation, data):
    with tempfile.TemporaryDirectory() as directory:
        base = Path(directory)
        shutil.copytree(HERE.parents[1] / "src", base / "src")
        for file in data.iterdir():
            (base / file.name).symlink_to(file)
        if mutation:
            file, before, after, _ = MUTATIONS[mutation]
            path = {"bucket": "services/s3/bucket", "client": "core/client", "operations": "core/operations", "parallel": "services/s3/parallel"}[file]
            replace(base / "src" / (path + ".zig"), before, after)
        with Server() as server:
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
                missed = not failure(server) if error is None else not result.returncode or "error: " + error not in result.stderr
                if missed or "error: " not in result.stderr and error:
                    sys.exit(f"Multipart mutation not detected: {mutation}\n{failure(server)}\n{result.stderr}")
                return
            if result.returncode or failure(server):
                sys.exit(f"Multipart fixture failed: {failure(server)}\n{result.stderr}")
            expected = {"small": SMALL, "large": FILES["large.bin"], "empty": b"", "options": SMALL, "flaky": SMALL,
                        "late": SMALL, "manual": FILES["first.bin"] + b"tail", "parallel": FILES["large.bin"],
                        "default": FILES["large.bin"], "resent": FILES["large.bin"], "slots-1": SMALL, "slots-2": SMALL}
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
