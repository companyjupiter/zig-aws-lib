"""Stream Bedrock events, exceptions, truncated bodies and stalls over loopback HTTP."""
from collections import Counter
from concurrent.futures import ThreadPoolExecutor
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import base64
import json
import select
import shutil
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time
import zlib

HERE = Path(__file__).resolve().parent
LONG = 20_000


def message(payload, **headers):
    block = b""
    for name, value in headers.items():
        name, value = (":" + name.replace("_", "-")).encode(), value.encode()
        block += bytes([len(name)]) + name + b"\x07" + struct.pack(">H", len(value)) + value
    body = json.dumps(payload).encode()
    prelude = struct.pack(">II", 16 + len(block) + len(body), len(block))
    data = prelude + struct.pack(">I", zlib.crc32(prelude)) + block + body
    return data + struct.pack(">I", zlib.crc32(data))


def event(kind, payload):
    return message(payload, message_type="event", event_type=kind, content_type="application/json")


START = event("messageStart", {"role": "assistant"})
DELTA = event("contentBlockDelta", {"contentBlockIndex": 0, "delta": {"text": "Hi"}, "p": "abc"})
END = event("messageStop", {"stopReason": "end_turn"}) + event("metadata", {"usage": {"totalTokens": 3}})


class Server(ThreadingHTTPServer):
    daemon_threads = True

    def handle_error(self, request, address):
        if not isinstance(sys.exc_info()[1], ConnectionError):  # The client may drop a connection at any time.
            super().handle_error(request, address)


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    disable_nagle_algorithm = True

    def log_message(self, *args):
        pass

    def setup(self):
        super().setup()
        with self.server.lock:
            self.server.connections += 1

    def head(self, *framing):
        self.send_response(200)
        self.send_header("x-amzn-requestid", "stream-id")
        self.send_header("Content-Type", "application/vnd.amazon.eventstream")
        for name, value in framing:
            self.send_header(name, value)
        self.end_headers()

    def chunk(self, data):
        self.wfile.write(b"%x\r\n%s\r\n" % (len(data), data))

    def closed(self, timeout=5):
        """Whether the client drops the connection instead of leaving it open."""
        readable, _, _ = select.select([self.connection], [], [], timeout)
        return bool(readable) and self.connection.recv(1, socket.MSG_PEEK) == b""

    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"]))
        server = self.server
        if self.path == "/":  # GetQueueUrl tells the server that the client has the first event.
            server.first_seen.set()
            return self.reply(200, {"QueueUrl": "seen"})
        _, model, name, action = self.path.split("/")
        with server.lock:
            server.counts[name] += 1
        if (action != ("invoke-with-response-stream" if name.startswith("chunks") else "converse-stream") or model != "model"
                or json.loads(body) != {"messages": []} or "accept;" not in self.headers["Authorization"]
                or self.headers["Accept"] != "application/vnd.amazon.eventstream"):
            return self.reply(400, {"__type": "WrongRequest"})
        try:
            self.serve(name)
        except OSError:
            with server.lock:
                server.dropped.add(name)
            self.close_connection = True

    def reply(self, code, payload, kind=None):
        data = json.dumps(payload).encode()
        self.send_response(code)
        self.send_header("Content-Length", str(len(data)))
        self.send_header("x-amzn-requestid", "error-id")
        if kind:
            self.send_header("x-amzn-errortype", kind)
        self.end_headers()
        self.wfile.write(data)

    def serve(self, name):
        if name == "rejected":
            return self.reply(429, {"message": "slow down"}, "ThrottlingException")
        if name == "headers":
            if self.closed():
                raise ConnectionResetError
            return
        if name == "sized":
            data = START + END + event("later", {})  # An event that AWS might add one day.
            self.head(("Content-Length", str(len(data))))
            return self.wfile.write(data)
        if name == "unframed":
            self.head(("Connection", "close"))
            self.close_connection = True
            return self.wfile.write(START + END)
        self.head(("Transfer-Encoding", "chunked"))
        if name == "chunks":
            for number in range(3):
                data = base64.b64encode(json.dumps({"n": number}).encode()).decode()
                self.chunk(event("chunk", {"bytes": data, "p": "ab"}))
        elif name == "chunks-empty":
            pass
        elif name == "first":
            self.chunk(START)
            if not self.server.first_seen.wait(5):
                raise ConnectionResetError
            self.chunk(DELTA + END)
        elif name == "exception":
            self.chunk(START + DELTA + message({"message": "secret"}, message_type="exception", exception_type="throttlingException"))
        elif name == "error":
            self.chunk(START + message({}, message_type="error", error_code="InternalFailure", error_message="secret"))
        elif name == "corrupt":
            self.chunk(START + DELTA[:-6] + b"!" + DELTA[-5:] + END)
        elif name == "bad-json":
            broken = event("contentBlockDelta", {})
            data = broken[:-6] + b"{{"
            self.chunk(START + data + struct.pack(">I", zlib.crc32(data)) + END)
        elif name == "cut-message":
            self.chunk(START + DELTA[:-5])
        elif name == "no-final":
            self.chunk(START + DELTA)
        elif name in ("cut-chunk", "cut-between"):
            self.wfile.write(b"%x\r\n%s" % (len(START + DELTA), START + DELTA[:-5]) if name == "cut-chunk"
                             else b"%x\r\n%s\r\n" % (len(START + END), START + END))
            self.close_connection = True
            return
        elif name in ("early", "cancel"):
            self.chunk(START)
            if self.closed():
                raise ConnectionResetError
            return
        elif name == "idle":  # Bytes keep arriving, but never a whole event.
            self.chunk(START)
            for byte in DELTA[:-1] * 5:
                self.chunk(bytes([byte]))
                time.sleep(0.02)
        elif name in ("steady", "total"):
            self.chunk(START)
            for _ in range(10 if name == "steady" else 30):
                time.sleep(0.12)
                self.chunk(DELTA)
            self.chunk(END)
        elif name.startswith("long-"):
            self.chunk(START)
            for _ in range(int(name[5:]) // 100):
                self.chunk(DELTA * 100)
            self.chunk(END)
        self.chunk(b"")


MUTATIONS = {
    "cut-off": ("core/client", "if (s.req.reader.state != .ready) return", "if (false) return", "MissingStreamError"),
    "incomplete": ("services/bedrock/root", "if (s.complete) null else", "if (true) null else", "MissingStreamError"),
    "slot": ("core/client", "        s.client.root().request_slots.post(s.client.http.io);\n", "", "SlotLost"),
    "wait": ("core/client", "Client.timed(?eventstream.Message, io, read, .{s}, limit, late)", "s.read()", "CancellationNotPropagated"),
    "total": ("core/client", "deadline.compare(.lt, limit)", "deadline.compare(.gt, limit)", "MissingStreamError"),
    "memory": ("protocol/eventstream", "buffer.clearRetainingCapacity();", "buffer.* = .empty;", "Leak"),
}


def check(case):
    with tempfile.TemporaryDirectory() as directory:
        base = Path(directory)
        shutil.copytree(HERE.parents[1] / "src", base / "src")
        if case:
            module, before, after, _ = MUTATIONS[case]
            path = base / f"src/{module}.zig"
            source = path.read_text()
            if source.count(before) != 1:
                return f"Stale event stream mutation: {case}"
            path.write_text(source.replace(before, after))
        with Server(("127.0.0.1", 0), Handler) as server:
            server.lock, server.first_seen = threading.Lock(), threading.Event()
            server.counts, server.dropped, server.connections = Counter(), set(), 0
            (base / "options.zig").write_text(f"pub const loopback=true; pub const port:u16={server.server_port}; pub const long={LONG};")
            threading.Thread(target=server.serve_forever, daemon=True).start()
            try:
                result = subprocess.run([sys.argv[1], "run", "--dep", "aws", "--dep", "transport", f"-Mroot={HERE / 'eventstream.zig'}",
                                         "--dep", "transport", "-Maws=src/root.zig", "-Mtransport=options.zig"],
                                        cwd=base, text=True, capture_output=True, timeout=120)
            finally:
                server.shutdown()
            if case:
                if not result.returncode or f"error: {MUTATIONS[case][3]}" not in result.stderr:
                    return f"Event stream mutation not detected: {case}\n{result.stderr}"
            else:
                deadline = time.monotonic() + 2
                stopped = {"headers", "early", "cancel", "idle", "total"}
                while not stopped <= server.dropped and time.monotonic() < deadline:
                    time.sleep(0.01)
                repeated = {name: count for name, count in server.counts.items() if count != 1}
                if result.returncode or repeated or not stopped <= server.dropped:
                    return f"Event stream fixture failed: repeated={repeated} dropped={server.dropped}\n{result.stderr}"
        print("PASS event stream", case or "baseline", flush=True)


# Name cases after the compiler path to run only those.
cases = [None if name == "baseline" else name for name in sys.argv[2:]] or [None, *MUTATIONS]
with ThreadPoolExecutor(max_workers=4) as pool:
    errors = list(filter(None, pool.map(check, cases)))
if errors:
    sys.exit("\n".join(errors))
