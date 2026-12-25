"""Check parallel range downloads, object pinning and cleanup with a local HTTP fixture."""
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import threading

HERE = Path(__file__).resolve().parent
MIB = 1024 * 1024
LARGE, EXACT, HUGE = os.urandom(8 * MIB + 31), os.urandom(4 * MIB), os.urandom(40 * MIB)
DATA = {"large": LARGE, "huge": HUGE, "small": b"small\x00\xff", "empty": b"", "flaky": LARGE}
BROKEN = ("truncated", "replaced", "swapped", "resized", "shifted", "ignored", "long", "denied")


class Server(ThreadingHTTPServer):
    request_queue_size = 64
    daemon_threads = True

    def __init__(self):
        super().__init__(("127.0.0.1", 0), Handler)
        self.changed = threading.Condition()
        self.heads, self.active, self.peak = Counter(), Counter(), Counter()
        self.ranges, self.problems = {}, []

    def wait(self, reason, ready, timeout=10):
        """Wait inside `with self.changed`. The first problem fails the case, so nothing waits after it."""
        if not self.changed.wait_for(lambda: self.problems or ready(), timeout):
            self.problems.append(reason)
            self.changed.notify_all()


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *args):
        pass

    def reply(self, code, body=b"", length=None, **headers):
        self.send_response(code)
        self.send_header("Content-Length", str(len(body) if length is None else length))
        for name, value in headers.items():
            self.send_header(name.replace("_", "-"), value)
        self.end_headers()
        try:
            self.wfile.write(body)
        except ConnectionError:
            self.close_connection = True

    def do_HEAD(self):
        server, name = self.server, self.path.lstrip("/")
        with server.changed:
            server.heads[name] += 1
            if name == "watch":
                server.wait("held ranges never arrived", lambda: len(server.ranges.get("held", ())) == 4)
        tag = {} if name == "untagged" else {"ETag": f'"{name}"'}
        self.reply(200, length=len(DATA.get(name, EXACT)), **tag)

    def do_GET(self):
        server, name = self.server, self.path.lstrip("/")
        first, last = map(int, re.fullmatch(r"bytes=(\d+)-(\d+)", self.headers["Range"]).groups())
        data = DATA.get(name, EXACT)
        with server.changed:
            if self.headers["If-Match"] != f'"{name}"':
                server.problems.append(f"{name}: the object is not pinned")
            seen = server.ranges.setdefault(name, [])
            seen.append((first, last))
            again = seen.count((first, last))
            server.active[name] += 1
            server.peak[name] = max(server.peak[name], server.active[name])
            server.changed.notify_all()
            if name in ("large", "exact") and first < 4 * MIB and again == 1 and server.peak[name] <= 4:
                server.wait(f"{name}: ranges are not requested in parallel", lambda: len(seen) >= 4)
                if first == 0:  # The first range arrives last.
                    server.wait(f"{name}: other ranges wait for the first", lambda: server.active[name] == 1)
        body = data[first:last + 1]
        tag, start, total, length, code = f'"{name}"', first, len(data), None, 206
        if name == "held":
            self.connection.settimeout(15)
            try:
                canceled = not self.connection.recv(1)
            except ConnectionError:
                canceled = True
            except TimeoutError:
                canceled = False
            if not canceled:
                server.problems.append("held: a range was never canceled")
            self.close_connection = True
        with server.changed:
            server.active[name] -= 1
            server.changed.notify_all()
        if name == "held":
            return
        if first == 2 * MIB and (name == "truncated" or (name == "flaky" and again == 1)):
            length, body = len(body), body[:300_000]
            self.close_connection = True
        if first == 3 * MIB:
            if name == "flaky" and again == 1:
                return self.reply(503, b"<Error><Code>SlowDown</Code></Error>")
            if name == "replaced":
                return self.reply(412, b"<Error><Code>PreconditionFailed</Code></Error>")
            if name == "denied":
                return self.reply(403, b"<Error><Code>AccessDenied</Code></Error>")
            if name == "swapped":
                tag = '"new"'
            if name == "resized":
                total += 1
            if name == "shifted":
                start -= 1
            if name == "long":
                body += b"x"
            if name == "ignored":
                code, body = 200, data
        self.reply(code, body, length, ETag=tag, Content_Range=f"bytes {start}-{start + last - first}/{total}")


def replace(path, before, after):
    text = path.read_text()
    if text.count(before) != 1:
        sys.exit("Stale range mutation: " + before)
    path.write_text(text.replace(before, after))


MUTATIONS = {
    # name: (original, broken, expected error, or None if the server notices)
    "pin": ('.name = "if-match", .value = job.etag', '.name = "if-match", .value = "*"', None),
    "etag": ("!eq(u8, reply.etag orelse job.etag, job.etag)", "false", "ReplacementAccepted"),
    "size": ("r.total != job.size or ", "", "ReplacementAccepted"),
    "position": ("if (r.first != range.first or r.last != range.last or", "if (", "WrongRangeAccepted"),
    "again": ("attempt >= client.retry_policy.max_attempts", "attempt >= 1", "UnexpectedEndOfStream|ReadFailed|EndOfStream"),
    "sequential": ("const tasks = @min(limit, count);", "const tasks = @min(limit, count, 1);", None),
    "offset": ("out.pos = range.first;", "out.pos = 0;", ""),
    "checksum": ("try verifySha256(try hashTemporary(&temporary, io), expected, null, null);", "_ = expected;", "CorruptFileAccepted"),
}
PARTS = [(n * MIB, min((n + 1) * MIB, len(LARGE)) - 1) for n in range(9)]
RANGES = {
    "large": PARTS,
    "exact": PARTS[:4] * 2,  # Downloaded again with a wrong checksum.
    "small": [(0, 6)] * 2,  # Downloaded again over an existing file.
    "huge": [(n * 8 * MIB, (n + 1) * 8 * MIB - 1) for n in range(5)],
    "flaky": sorted(PARTS + PARTS[2:4]),
    "held": PARTS[:4],
    "slots": PARTS[:4],
}


def failure(server):
    """The first unexpected request pattern, if any."""
    if server.problems:
        return server.problems
    ranges = {k: sorted(v) for k, v in server.ranges.items() if k not in BROKEN}
    if ranges != {k: sorted(v) for k, v in RANGES.items()}:
        return ranges
    if server.ranges["truncated"].count(PARTS[2]) != 3 or set(server.ranges) != {*RANGES, *BROKEN}:
        return server.ranges
    peaks = {k: server.peak[k] for k in ("large", "exact", "slots")}
    if peaks != {"large": 4, "exact": 4, "slots": 1}:
        return peaks
    extra = {"exact": 2, "small": 2}
    expected = {k: extra.get(k, 1) for k in (*RANGES, *BROKEN, "empty", "untagged", "limited", "watch")}
    return None if server.heads == expected else server.heads


def check(mutation):
    with tempfile.TemporaryDirectory() as directory:
        base = Path(directory)
        out = base / "out"
        out.mkdir()
        shutil.copytree(HERE.parents[1] / "src", base / "src")
        if mutation:
            replace(base / "src/services/s3/bucket.zig", *MUTATIONS[mutation][:2])
        with Server() as server:
            (base / "options.zig").write_text(f"pub const loopback=true; pub const port:u16={server.server_port}; "
                                              f'pub const sha256="{hashlib.sha256(LARGE).hexdigest()}";')
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                exe = base / "ranges-check"
                build = subprocess.run([sys.argv[1], "build-exe", "--dep", "aws", "--dep", "transport", f"-Mroot={HERE / 'ranges.zig'}",
                                        "--dep", "transport", "-Maws=src/root.zig", "-Mtransport=options.zig", f"-femit-bin={exe}"],
                                       cwd=base, text=True, capture_output=True, timeout=150)
                if build.returncode:
                    sys.exit("Range fixture compile failed\n" + build.stderr)
                result = subprocess.run([exe], cwd=base, text=True, capture_output=True, timeout=60)
                if mutation:
                    error = MUTATIONS[mutation][2]
                    detected = failure(server) if error is None else result.returncode and re.search(f"error: ({error})", result.stderr)
                    if not detected:
                        sys.exit(f"Range mutation not detected: {mutation}\n{failure(server)}\n{result.stderr}")
                    return
                if result.returncode or failure(server):
                    sys.exit(f"Range fixture failed: {failure(server)}\n{result.stderr}")
                expected = {"large": LARGE, "exact": EXACT, "small": DATA["small"], "empty": b"", "huge": HUGE,
                            "flaky": LARGE, "existing": b"preserve", "slots": EXACT}
                if {p.name for p in out.iterdir()} != {name + ".bin" for name in expected}:
                    sys.exit(f"Temporary or partial files remain: {sorted(p.name for p in out.iterdir())}")
                for name, data in expected.items():
                    if (out / (name + ".bin")).read_bytes() != data:
                        sys.exit("Downloaded bytes differ: " + name)
                if os.name == "posix":
                    import resource

                    def limit_file_size():
                        signal.signal(signal.SIGXFSZ, signal.SIG_IGN)
                        resource.setrlimit(resource.RLIMIT_FSIZE, (4096, 4096))
                    disk = subprocess.run([exe, "disk-failure"], cwd=base, text=True, capture_output=True, timeout=60,
                                          preexec_fn=limit_file_size, restore_signals=False)
                    if disk.returncode or len(list(out.iterdir())) != len(expected):
                        sys.exit("Disk error or cleanup check failed\n" + disk.stderr)
            finally:
                server.shutdown()


with ThreadPoolExecutor(max_workers=4) as pool:
    cases = (None, *MUTATIONS)
    for mutation, _ in zip(cases, pool.map(check, cases)):
        print("PASS ranges", mutation or "baseline", flush=True)
