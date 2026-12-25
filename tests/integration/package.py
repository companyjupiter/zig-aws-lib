"""Install a local archive in a clean consumer and check its credential boundary."""
from pathlib import Path
import os
import re
import shutil
import subprocess
import sys
import tarfile
import tempfile

ROOT = Path(__file__).resolve().parents[2]
ZIG = sys.argv[1] if len(sys.argv) > 1 else "zig"


def check(directory, mutated):
    package = directory / "package"
    consumer = directory / "consumer"
    ignore = shutil.ignore_patterns(".zig-cache", "zig-out", "__pycache__")
    shutil.copytree(ROOT / "example", consumer, ignore=ignore)
    package.mkdir()
    for name in ("build.zig", "build.zig.zon", "LICENSE", "CHANGELOG.md", "README.md", "README.ko.md", "CONTRIBUTING.md", "CONTRIBUTING.ko.md", ".gitignore"):
        shutil.copy2(ROOT / name, package)
    for name in ("src", "example", "tests", "docs"):
        shutil.copytree(ROOT / name, package / name, ignore=ignore)
    app = directory / "sender"
    subprocess.run([sys.executable, package / "example/new_app.py", "sqs/send_message", app], check=True)
    if (app / "src/operation.zig").read_bytes() != (package / "example/sqs/send_message.zig").read_bytes():
        sys.exit("Wrong operation copied")
    main = package / "src/core/client.zig"
    if mutated:
        main.write_text(main.read_text().replace("error.MissingRegion", "error.MissingCredentials"))
    env = {k: v for k, v in os.environ.items() if not k.startswith("AWS_")}
    command = [ZIG, "build", "run"]
    help_run = subprocess.run(command, cwd=app, env=env, capture_output=True, text=True, timeout=180)
    if help_run.returncode or "--live" not in help_run.stderr:
        sys.exit("Expected offline app usage\n" + help_run.stderr)
    live = subprocess.run(command + ["--", "--live"], cwd=app, env=env, capture_output=True, text=True, timeout=180)
    expected = "MissingCredentials" if mutated else "MissingRegion"
    if not live.returncode or "error: " + expected not in live.stderr:
        sys.exit("Unexpected application credential guard\n" + live.stderr)
    if mutated:
        client = package / "src/core/client.zig"
        code = client.read_text()
        target = "c.provider orelse return error.MissingCredentials"
        if code.count(target) != 1:
            sys.exit("Stale credential mutation")
        client.write_text(code.replace(target, "c.provider orelse return error.ExpiredCredentials"))
    archive = consumer / "aws.tar.gz"
    with tarfile.open(archive, "w:gz") as out:
        out.add(package, arcname="aws")
    manifest = consumer / "build.zig.zon"
    manifest.write_text(manifest.read_text().replace('.zig_aws_lib = .{ .path = ".." },', ''))
    subprocess.run([ZIG, "fetch", "--save=zig_aws_lib", "./aws.tar.gz"], cwd=consumer, check=True)
    result = subprocess.run([ZIG, "build", "run"], cwd=consumer, capture_output=True, text=True, timeout=180)
    if mutated:
        if result.returncode == 0 or "error: ExpiredCredentials" not in result.stderr:
            sys.exit("Consumer missed credential mutation\n" + result.stderr)
    elif result.returncode:
        sys.exit(result.stderr)
    else:
        help_text = subprocess.check_output([ZIG, "build", "--help"], cwd=consumer, text=True)
        commands = set(re.findall(r"^  example-([a-z0-9-]+) ", help_text, re.M))
        ran = set(re.findall(r"^([a-z0-9-]+) \(offline\)$", result.stderr, re.M))
        files = {p.parent.name + "-" + p.stem.replace("_", "-") for p in (ROOT / "example").glob("*/*.zig") if p.parent.name != "application"}
        if not files or commands != files or ran != files:
            sys.exit(f"Example mismatch: commands {commands ^ files}, executed {ran ^ files}")


for mutated in (False, True):
    with tempfile.TemporaryDirectory() as tmp:
        check(Path(tmp), mutated)
print("Package installation passed, credential mutation detected")
