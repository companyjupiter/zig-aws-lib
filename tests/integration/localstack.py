"""Run only against a fresh LocalStack container on a random loopback port."""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time

HERE = Path(__file__).resolve().parent


def docker(*args):
    return subprocess.check_output(["docker", *args], text=True, timeout=90).strip()


def exercise(tmp, port, mutated):
    name = "mutant" if mutated else "jobs"
    (tmp / "options.zig").write_text(
        f'pub const loopback = true; pub const port: u16 = {port}; pub const queue = "{name}";')
    shutil.copytree(HERE.parents[1] / "src", tmp / "src")
    if mutated:
        path = tmp / "src/services/sqs/root.zig"
        source = path.read_text()
        target = ".VisibilityTimeout = seconds"
        if source.count(target) != 1:
            sys.exit("Stale visibility mutation")
        path.write_text(source.replace(target, ".VisibilityTimeout = @max(seconds, 30)"))
    result = subprocess.run([
        sys.argv[1], "run", "--cache-dir", ".zig-cache", "--dep", "aws", "--dep", "transport",
        f"-Mroot={HERE / 'localstack.zig'}", "--dep", "transport", "-Maws=src/root.zig",
        "-Mtransport=options.zig",
    ], cwd=tmp, capture_output=True, text=True, timeout=180)
    if mutated:
        if result.returncode == 0 or "error: NotRedelivered" not in result.stderr:
            sys.exit("Expected visibility mutation to prevent redelivery\n" + result.stderr)
        print("Detected visibility mutation")
    elif result.returncode:
        sys.exit(result.stderr)
    else:
        print("Standard queue delivery, visibility, redelivery, deletion and FIFO deduplication passed")


container = docker("run", "--rm", "-d", "-p", "127.0.0.1::4566", "-e", "SERVICES=sqs",
                   "-e", "AWS_DEFAULT_REGION=us-east-1", "-e", "DISABLE_EVENTS=1", "localstack/localstack:3")
try:
    port = int(docker("port", container, "4566/tcp").removeprefix("127.0.0.1:"))
    for _ in range(30):
        if "Ready." in docker("logs", container):
            break
        time.sleep(1)
    else:
        sys.exit("LocalStack did not become ready")
    for queue in ("jobs", "mutant", "orders.fifo"):
        options = ["--attributes", "FifoQueue=true"] if queue.endswith(".fifo") else []
        docker("exec", container, "awslocal", "sqs", "create-queue", "--queue-name", queue, *options)
    for mutated in (False, True):
        with tempfile.TemporaryDirectory() as directory:
            exercise(Path(directory), port, mutated)
finally:
    docker("rm", "-f", container)
