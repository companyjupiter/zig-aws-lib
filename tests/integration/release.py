"""Build a versioned archive from a committed checkout and verify it in an isolated app."""
from pathlib import Path
import os
import re
import shutil
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[2]
ZIG = sys.argv[1] if len(sys.argv) > 1 else "zig"


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT)


commit = git("rev-parse", "HEAD").decode().strip()
manifest = git("show", f"{commit}:build.zig.zon").decode()
version = re.search(r'\.version = "([0-9A-Za-z.+-]+)"', manifest)[1]
minimum = re.search(r'\.minimum_zig_version = "([^"]+)"', manifest)[1]
if subprocess.check_output([ZIG, "version"], text=True).strip() != minimum:
    sys.exit(f"Run release checks with Zig {minimum}")
name = f"zig-aws-lib-{version}"
archive = git("archive", "--format=tar.gz", f"--prefix={name}/", commit)
with tempfile.TemporaryDirectory() as directory:
    app = Path(directory)
    for file in ("build.zig", "build.zig.zon"):
        (app / file).write_bytes(git("show", f"{commit}:example/application/{file}"))
    zon = app / "build.zig.zon"
    zon.write_text(zon.read_text().replace('.zig_aws_lib = .{ .path = "../.." }', ''))
    (app / "src").mkdir()
    (app / "src/main.zig").write_text('''const std = @import("std");
const aws = @import("aws");
pub fn main(init: std.process.Init) !void {
    var client = try aws.Client.init(init.gpa, init.io, "us-east-1");
    defer client.deinit();
    if (client.resolve(0)) |_| return error.UnexpectedCredentials else |err|
        if (err != error.MissingCredentials) return err;
}
''')
    filename = f"{name}.tar.gz"
    (app / filename).write_bytes(archive)
    env = {k: v for k, v in os.environ.items() if not k.startswith("AWS_")}
    class ArchiveHandler(BaseHTTPRequestHandler):
        def do_GET(self):
            if self.path != "/" + filename:
                self.send_error(404)
                return
            self.send_response(200)
            self.send_header("Content-Length", str(len(archive)))
            self.send_header("Content-Type", "application/gzip")
            self.end_headers()
            self.wfile.write(archive)

    with ThreadingHTTPServer(("127.0.0.1", 0), ArchiveHandler) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        url = f"http://127.0.0.1:{server.server_port}/{filename}"
        env["NO_PROXY"] = env["no_proxy"] = "127.0.0.1"
        subprocess.run([ZIG, "fetch", "--save=zig_aws_lib", url], cwd=app, env=env, check=True)
        pin = re.search(r'\.hash = "([^"]+)"', zon.read_text())
        if not pin or not pin[1].startswith(f"zig_aws_lib-{version}-") or ".path =" in zon.read_text():
            sys.exit("Expected a versioned package hash and no checkout dependency")
        shutil.rmtree(app / "zig-pkg")
        pinned = zon.read_text()
        changed = pin[1][:-2] + ("A" if pin[1][-2] != "A" else "B") + pin[1][-1]
        zon.write_text(pinned.replace(pin[1], changed))
        bad = subprocess.run([ZIG, "build", "run"], cwd=app, env=env, capture_output=True, text=True, timeout=180)
        if bad.returncode == 0 or "hash" not in bad.stderr.lower() or pin[1] not in bad.stderr:
            sys.exit("Expected rejection of modified package hash: " + bad.stderr)
        zon.write_text(pinned)
        if (app / "zig-pkg").exists():
            shutil.rmtree(app / "zig-pkg")
        subprocess.run([ZIG, "build", "run"], cwd=app, env=env, check=True, timeout=180)
        server.shutdown()
    output = ROOT / "zig-out" / commit
    output.mkdir(parents=True, exist_ok=True)
    (output / filename).write_bytes(archive)
    print(output / filename)
    print(pin[1])
