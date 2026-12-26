"""Build the release archive of the HEAD commit and check it the way a user would meet it.

A clean app with an empty package cache pins the last release, upgrades to this archive and goes back.
A changed archive and a changed hash must both be rejected. Nothing is published.
"""
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import hashlib
import io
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
MAIN = '''const std = @import("std");
const aws = @import("aws");
pub fn main(init: std.process.Init) !void {
    var client = try aws.Client.init(init.gpa, init.io, "us-east-1");
    defer client.deinit();
    if (client.resolve(0)) |_| return error.UnexpectedCredentials else |err|
        if (err != error.MissingCredentials) return err;
}
'''


def git(*args):
    return subprocess.check_output(["git", *args], cwd=ROOT)


def show(commit, path):
    return git("show", f"{commit}:{path}").decode()


def numbers(version):
    return tuple(map(int, version.removesuffix("-dev").split(".")))


def pack(commit, version):
    return git("archive", "--format=tar.gz", f"--prefix=zig-aws-lib-{version}/", commit)


def tamper(archive):
    """Add one comment to one source file. The archive still unpacks and compiles."""
    out = io.BytesIO()
    with tarfile.open(fileobj=io.BytesIO(archive)) as old, tarfile.open(fileobj=out, mode="w:gz") as new:
        for member in old:
            data = old.extractfile(member).read() if member.isfile() else b""
            if member.name.endswith("/src/root.zig"):
                data += b"// changed\n"
                member.size = len(data)
            new.addfile(member, io.BytesIO(data))
    return out.getvalue()


def unready(commit, version):
    """List what a release still needs. Versions that end in -dev are not releases."""
    if version.endswith("-dev"):
        return []
    files = git("ls-tree", "-r", "--name-only", commit).decode().splitlines()
    missing = [f"{page} has no section for {version}" for page in ("CHANGELOG.md", "docs/upgrading.md", "docs/upgrading.ko.md")
               if not re.search(rf"^## {re.escape(version)}$", show(commit, page), re.M)]
    if f"tests/api/{version}.txt" not in files:
        missing.append(f"tests/api has no list for {version}")
    if git("tag", "--list", f"v{version}") and git("rev-parse", f"v{version}^{{commit}}").decode().strip() != commit:
        missing.append(f"v{version} is already published from another commit")
    return missing


class App:
    """An app outside the repository, with its own package cache."""

    def __init__(self, path, commit):
        self.path, self.zon, self.cache = path, path / "build.zig.zon", path / "global-cache"
        (path / "src").mkdir()
        (path / "src/main.zig").write_text(MAIN)
        (path / "build.zig").write_text(show(commit, "example/application/build.zig"))
        self.zon.write_text(show(commit, "example/application/build.zig.zon").replace('.zig_aws_lib = .{ .path = "../.." }', ''))
        self.env = {k: v for k, v in os.environ.items() if not k.startswith("AWS_")}
        self.env.update(ZIG_GLOBAL_CACHE_DIR=str(self.cache), NO_PROXY="127.0.0.1", no_proxy="127.0.0.1")

    def fetch(self, url, version):
        """Install as the README says, and return the hash that Zig pinned."""
        subprocess.run([ZIG, "fetch", "--save=zig_aws_lib", url], cwd=self.path, env=self.env, check=True)
        pins = re.findall(r'\.hash = "([^"]+)"', self.zon.read_text())
        if len(pins) != 1 or not pins[0].startswith(f"zig_aws_lib-{version}-") or ".path =" in self.zon.read_text():
            sys.exit(f"Expected one pinned package, version {version}, and no checkout dependency: {pins}")
        return pins[0]

    def run(self):
        """Download the pinned package again, build and run."""
        for packages in (self.path / "zig-pkg", self.cache / "p"):
            shutil.rmtree(packages, ignore_errors=True)
        return subprocess.run([ZIG, "build", "run"], cwd=self.path, env=self.env, capture_output=True, text=True, timeout=180)

    def works(self, step):
        result = self.run()
        if result.returncode:
            sys.exit(f"{step} failed\n{result.stderr}")
        print("PASS", step, flush=True)

    def rejects(self, step, pin):
        result = self.run()
        if result.returncode == 0 or "hash mismatch" not in result.stderr or pin not in result.stderr:
            sys.exit(f"{step} was not rejected for its hash\n{result.stderr}")
        print("PASS", step, "is rejected", flush=True)


def main():
    commit = git("rev-parse", "HEAD").decode().strip()
    manifest = show(commit, "build.zig.zon")
    version = re.search(r'\.version = "([0-9A-Za-z.+-]+)"', manifest)[1]
    minimum = re.search(r'\.minimum_zig_version = "([^"]+)"', manifest)[1]
    if subprocess.check_output([ZIG, "version"], text=True).strip() != minimum:
        sys.exit(f"Run release checks with Zig {minimum}")
    if missing := unready(commit, version):
        sys.exit("Not ready for release:\n" + "\n".join(f"  {line}" for line in missing))
    tags = [tag[1:] for tag in git("tag", "--list", "v*").decode().split()]
    previous = max((tag for tag in tags if numbers(tag) < numbers(version)), key=numbers, default=None)
    if not previous:
        sys.exit("Fetch the release tags first: git fetch --tags")
    archive = pack(commit, version)
    if archive != pack(commit, version):
        sys.exit("The archive is not reproducible")
    files = {"/new.tar.gz": archive, "/old.tar.gz": pack(f"v{previous}", previous)}

    class Archives(BaseHTTPRequestHandler):
        def do_GET(self):
            body = files[self.path]
            self.send_response(200)
            self.send_header("Content-Length", str(len(body)))
            self.send_header("Content-Type", "application/gzip")
            self.end_headers()
            self.wfile.write(body)

        def log_message(self, *_):
            pass

    with tempfile.TemporaryDirectory() as directory, ThreadingHTTPServer(("127.0.0.1", 0), Archives) as server:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        url = f"http://127.0.0.1:{server.server_port}"
        app = App(Path(directory), commit)
        app.fetch(url + "/old.tar.gz", previous)
        old = app.zon.read_text()
        app.works(f"Install {previous}")
        pin = app.fetch(url + "/new.tar.gz", version)
        new = app.zon.read_text()
        app.works(f"Upgrade to {version}")
        files["/new.tar.gz"] = tamper(archive)
        app.rejects("A changed archive", pin)
        files["/new.tar.gz"] = archive
        app.zon.write_text(new.replace(pin, pin[:-2] + ("A" if pin[-2] != "A" else "B") + pin[-1]))
        app.rejects("A changed hash", pin)
        app.zon.write_text(new)
        app.fetch(url + "/old.tar.gz", previous)
        if app.zon.read_text() != old:
            sys.exit(f"Going back to {previous} left a different build.zig.zon")
        app.works(f"Go back to {previous}")
        server.shutdown()
    output = ROOT / "zig-out" / commit
    output.mkdir(parents=True, exist_ok=True)
    name = f"zig-aws-lib-{version}.tar.gz"
    digest = hashlib.sha256(archive).hexdigest()
    (output / name).write_bytes(archive)
    (output / f"{name}.sha256").write_text(f"{digest}  {name}\n")
    print(f"commit   {commit}\narchive  {output / name}\nsha256   {digest}\nhash     {pin}")


if __name__ == "__main__":
    main()
