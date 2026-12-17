"""Run only against a disposable AWS Emulator or LocalStack container on a random loopback port."""
from pathlib import Path
import configparser
import os
import shutil
import subprocess
import sys
import tempfile
import time

HERE = Path(__file__).resolve().parent


def docker(*args):
    return subprocess.check_output(["docker", *args], text=True, timeout=90).strip()


def exercise(tmp, port, mutation, env):
    name = "mutant" if mutation else "jobs"
    (tmp / "options.zig").write_text(
        f'pub const loopback = true; pub const tls = {str(official).lower()}; pub const port: u16 = {port}; pub const queue = "{name}";')
    shutil.copytree(HERE.parents[1] / "src", tmp / "src")
    if mutation == "flush":
        path = tmp / "src/core/client.zig"
        source = path.read_text()
        target = "if (method.requestHasBody()) try req.connection.?.flush();"
        if source.count(target) != 1:
            sys.exit("Stale TLS flush mutation")
        path.write_text(source.replace(target, ""))
    elif mutation == "visibility":
        path = tmp / "src/services/sqs/root.zig"
        source = path.read_text()
        target = ".VisibilityTimeout = seconds"
        if source.count(target) != 1:
            sys.exit("Stale visibility mutation")
        path.write_text(source.replace(target, ".VisibilityTimeout = @max(seconds, 30)"))
    result = subprocess.run([
        sys.argv[1], "run", "--cache-dir", ".zig-cache", "--dep", "aws", "--dep", "transport",
        f"-Mroot={HERE / 'emulator.zig'}", "--dep", "transport", "-Maws=src/root.zig",
        "-Mtransport=options.zig",
    ], cwd=tmp, env=env, capture_output=True, text=True, timeout=180)
    if mutation:
        expected = "AwsTimeout" if mutation == "flush" else "NotRedelivered"
        if result.returncode == 0 or f"error: {expected}" not in result.stderr:
            sys.exit(f"Expected {expected} for {mutation} mutation\n" + result.stderr)
        print(f"Detected {mutation} mutation")
    elif result.returncode:
        sys.exit(result.stderr)
    else:
        print("Standard queue delivery, visibility, redelivery, deletion and FIFO deduplication passed")


def setup_aws(container, port, directory, env):
    for name in ("ca.pem", "emulator_credentials"):
        docker("cp", f"{container}:/home/emulator/.aws/emulator/9297/{name}", str(directory / name))
    profile = configparser.ConfigParser(interpolation=None)
    profile.read(directory / "emulator_credentials")
    keys = profile["default"]
    env.update(AWS_ACCESS_KEY_ID=keys["aws_access_key_id"], AWS_SECRET_ACCESS_KEY=keys["aws_secret_access_key"],
               AWS_EC2_METADATA_DISABLED="true", AWS_CONFIG_FILE=os.devnull, AWS_SHARED_CREDENTIALS_FILE=os.devnull,
               NO_PROXY="localhost,127.0.0.1")
    return ["aws", "--endpoint-url", f"https://127.0.0.1:{port}", "--ca-bundle", str(directory / "ca.pem"),
            "--region", "us-east-1", "--no-cli-pager"]


official = sys.argv[2] == "emulator"
if official:
    image = os.environ.get("AWS_EMULATOR_IMAGE", "aws-emulator:latest")
    internal = "9297"
    args = ["--pull=never", "--memory=2g", "-e", "HOME=/home/emulator", "-e", "EMULATOR_BIND_ADDRESS=0.0.0.0",
            image, "--telemetry", "off", "--auth", "on"]
else:
    internal = "4566"
    args = ["-e", "SERVICES=sqs", "-e", "AWS_DEFAULT_REGION=us-east-1", "-e", "DISABLE_EVENTS=1", "localstack/localstack:3"]

container = docker("run", "--rm", "-d", "-p", f"127.0.0.1::{internal}", *args)
try:
    port = int(docker("port", container, internal + "/tcp").removeprefix("127.0.0.1:"))
    for _ in range(30):
        if official:
            if subprocess.run(["docker", "exec", container, "sh", "-c",
                               "test -s /home/emulator/.aws/emulator/9297/emulator_credentials && test -s /home/emulator/.aws/emulator/9297/ca.pem"]).returncode == 0:
                break
        elif "Ready." in docker("logs", container):
            break
        time.sleep(1)
    else:
        sys.exit("Emulator did not become ready")
    with tempfile.TemporaryDirectory() as directory:
        base = Path(directory)
        env = {k: v for k, v in os.environ.items() if not k.startswith("AWS_")}
        cli = setup_aws(container, port, base, env) if official else ["docker", "exec", container, "awslocal"]
        for queue in ("jobs", "mutant", "orders.fifo"):
            options = ["--attributes", "FifoQueue=true"] if queue.endswith(".fifo") else []
            subprocess.run([*cli, "sqs", "create-queue", "--queue-name", queue, *options],
                           env=env, stdout=subprocess.DEVNULL, check=True, timeout=30)
        mutations = [None, "visibility"]
        if official:
            mutations.append("flush")
        for mutation in mutations:
            tmp = base / (mutation or "baseline")
            tmp.mkdir()
            if official:
                shutil.copyfile(base / "ca.pem", tmp / "ca.pem")
            exercise(tmp, port, mutation, env)
finally:
    docker("rm", "-f", container)
