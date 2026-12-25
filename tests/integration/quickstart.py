"""Follow the installation steps and the quick start of the README in an empty project, against a local server."""
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile
import threading

ROOT = Path(__file__).resolve().parents[2]
ZIG = sys.argv[1] if len(sys.argv) > 1 else "zig"
README = (ROOT / "README.md").read_text(encoding="utf-8")
ANSWER = b"<GetCallerIdentityResponse><GetCallerIdentityResult><Account>123456789012</Account><Arn>arn</Arn><UserId>id</UserId></GetCallerIdentityResult></GetCallerIdentityResponse>"
INSTALL = re.compile(r"^(zig fetch --save=\S+) \"(git\+https://\S+)\"$", re.M)
BUILD = re.compile(r"```zig\n(const dep = .*?)```", re.S)
MAIN = re.compile(r"```zig\n(const std = [^`]*?pub fn main\(.*?)```", re.S)


class Server(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    requests = []

    def do_POST(self):
        body = self.rfile.read(int(self.headers["content-length"])).decode()
        self.requests.append((body, self.headers["authorization"], self.headers["x-amz-security-token"]))
        self.send_response(200)
        self.send_header("content-length", str(len(ANSWER)))
        self.end_headers()
        self.wfile.write(ANSWER)

    def log_message(self, *_):
        pass


def edit(path, before, after):
    text = path.read_text()
    if text.count(before) != 1:
        sys.exit(f"Expected this once in {path.name}: {before}")
    path.write_text(text.replace(before, after))


def pack(directory, port):
    """Pack the files that users download, set to talk to the local server instead of AWS."""
    package = directory / "package"
    package.mkdir()
    paths = re.search(r"\.paths = \.\{(.*?)\}", (ROOT / "build.zig.zon").read_text(), re.S)[1]
    for name in re.findall(r'"([^"]+)"', paths):
        copy = shutil.copytree if (ROOT / name).is_dir() else shutil.copy2
        copy(ROOT / name, package / name)
    edit(package / "build.zig", '"loopback", false', '"loopback", true')
    edit(package / "src/core/client.zig", "if (fixture) 0 else {}", f"if (fixture) {port} else {{}}")
    with tarfile.open(directory / "aws.tar.gz", "w:gz") as archive:
        archive.add(package, arcname="aws")


def run(app, *command, **options):
    # Without the caller's own keys, region and profile.
    env = {k: v for k, v in os.environ.items() if not k.startswith("AWS_")} | options
    return subprocess.run(command, cwd=app, env=env, text=True, capture_output=True, timeout=170)


def main():
    install, build, program = (pattern.search(README) for pattern in (INSTALL, BUILD, MAIN))
    for page in ("README.ko.md", "docs/index.md", "docs/index.ko.md", "docs/upgrading.md", "docs/upgrading.ko.md"):
        text = (ROOT / page).read_text(encoding="utf-8")
        if install[0] not in text or build[0] not in text or "upgrading" not in page and program[0] not in text:
            sys.exit(f"{page} does not have the same installation steps and quick start as README.md")
    server = HTTPServer(("127.0.0.1", 0), Server)
    threading.Thread(target=server.serve_forever, daemon=True).start()
    with tempfile.TemporaryDirectory() as directory:
        directory = Path(directory)
        pack(directory, server.server_port)
        app = directory / "app"
        app.mkdir()
        for command in ([ZIG, "init"], [ZIG, *install[1].split()[1:], "../aws.tar.gz"]):
            result = run(app, *command)
            if result.returncode:
                sys.exit(f"{command[1]} failed\n{result.stderr}")
        edit(app / "build.zig", "    b.installArtifact(exe);", build[1] + "    b.installArtifact(exe);")
        keys = {"AWS_REGION": "us-east-1", "AWS_ACCESS_KEY_ID": "AKIDEXAMPLE", "AWS_SECRET_ACCESS_KEY": "secret", "AWS_SESSION_TOKEN": "session"}
        # Printing another field has to be noticed, or the output was not checked at all.
        for code, expected in ((program[1], True), (program[1].replace("identity.account", "identity.arn"), False)):
            (app / "src/main.zig").write_text(code)
            result = run(app, ZIG, "build", "run", **keys)
            if result.returncode or ("Account 123456789012\n" in result.stderr) != expected:
                sys.exit(f"Unexpected result of the quick start\n{result.stderr}")
    server.shutdown()
    for body, authorization, token in Server.requests:
        if "Action=GetCallerIdentity" not in body or not re.search(r"Credential=AKIDEXAMPLE/\d{8}/us-east-1/sts/aws4_request", authorization) or token != "session":
            sys.exit(f"Unexpected request {body}")
    if len(Server.requests) != 2:
        sys.exit(f"Expected 2 requests, got {len(Server.requests)}")
    print("The README's installation steps and quick start work in an empty project")


main()
