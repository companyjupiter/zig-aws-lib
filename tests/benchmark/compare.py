"""Compare the library with the AWS SDKs for Go v2, Java 2.x and Python on the local benchmark server.

compare.py ZIG            Go and Java. Needs the versions in TOOLS on PATH. Maven reads MAVEN_ARGS.
compare.py ZIG --python   Python (boto3). Run it with the Python version in PYTHON.
"""
from pathlib import Path
import os
import platform
import re
import shutil
import statistics
import subprocess
import sys
import tempfile

import run

SOURCE = run.HERE / "compare"
TOOLS = {"go": "1.26.5", "java": "25.0.5.1", "mvn": "3.10.3"}
PYTHON = "3.15.3"
# The Java runtime compiles hot code while it runs, so every client gets a long warm-up.
SMALL, LARGE = {"warmup": 48000, "requests": 4800}, {"warmup": 4800, "requests": 480}
SCENARIOS = {name: LARGE if name.endswith("1m") else SMALL for name in run.SCENARIOS if name != "http_get_1k"}
# This Python does not compile hot code while it runs, so it needs no long warm-up.
PYTHON_SCENARIOS = {name: run.SCENARIOS[name] for name in SCENARIOS}
COLD = ["s3_get_1k", "dynamodb_get"]
COLD_RUNS = 20
ROUNDS = 3
# From jdeps, for the size of a deployment with its own Java runtime.
MODULES = "java.base,java.security.jgss,java.xml,jdk.net"


def check_tools(*only):
    for tool, version in TOOLS.items():
        if only and tool not in only:
            continue
        output = subprocess.run([tool, "version" if tool == "go" else "-version"], capture_output=True, text=True, check=True)
        if not re.search(rf"(?<![\d.]){re.escape(version)}(?![\d.])", output.stdout + output.stderr):
            sys.exit(f"Expected {tool} {version}")


def sdk_versions():
    module = (SOURCE / "go/go.mod").read_text()
    pom = (SOURCE / "java/pom.xml").read_text()
    return {
        "go": dict(re.findall(r"github.com/aws/aws-sdk-go-v2/?(\S*) (v\S+)$", module, re.M)),
        "java": re.search(r"<artifactId>bom</artifactId>\s*<version>(.+?)</version>", pom)[1],
    }


def tree_size(path):
    return sum(p.stat().st_size for p in path.rglob("*") if p.is_file() and not p.is_symlink())


def build(directory):
    zig = run.build(directory, "ReleaseFast", True)
    go = directory / "client-go"
    subprocess.run(["go", "build", "-trimpath", "-ldflags=-s -w", "-o", go, "."], check=True, cwd=SOURCE / "go", env=os.environ | {"CGO_ENABLED": "0"})
    java = directory / "java"
    shutil.copytree(SOURCE / "java", java, ignore=shutil.ignore_patterns("target"))
    subprocess.run(["mvn", "-B", "-q", "-f", java / "pom.xml", "package"], check=True, cwd=java)
    jars = [java / "target/client.jar", *sorted((java / "target/lib").glob("*.jar"))]
    runtime = directory / "runtime"
    subprocess.run(["jlink", "--add-modules", MODULES, "--strip-debug", "--no-header-files", "--no-man-pages", "--output", runtime], check=True, cwd=directory)
    main = ["-cp", ":".join(map(str, jars)), "Main"]
    clients = {"Zig": [zig], "Go": [go], "Java": ["java", *main]}
    jar_bytes = sum(jar.stat().st_size for jar in jars)
    sizes = {
        "Zig": run.build(directory, "ReleaseFast", False).stat().st_size, "Go": go.stat().st_size,
        "Java jars": jar_bytes, "Java jars and runtime": jar_bytes + tree_size(runtime),
    }
    return clients, [runtime / "bin/java", *main], sizes


def build_python(directory):
    """Install boto3 next to the client, as in an AWS Lambda package."""
    package = directory / "python"
    subprocess.run([sys.executable, "-m", "pip", "install", "-q", "--disable-pip-version-check", "--no-deps", "--only-binary", ":all:",
                    "--target", package, "-r", SOURCE / "python/requirements.txt"], check=True, cwd=directory)
    client = Path(shutil.copy(SOURCE / "python/client.py", package))
    clients = {"Zig": [run.build(directory, "ReleaseFast", True)], "Python": [sys.executable, client]}
    code = sum(p.stat().st_size for p in package.rglob("*") if p.is_file() and "__pycache__" not in p.parts)
    return clients, {"Zig": run.build(directory, "ReleaseFast", False).stat().st_size, "Python packages": code}


def measure(server_binary, clients, scenarios):
    cold, runs = [], []
    with run.Server(server_binary) as server:
        # The first start of each program reads it from disk, so it is not recorded.
        for number in range(COLD_RUNS + 1):
            for scenario in COLD:
                for sdk, client in clients.items():
                    result = server.run(client, "time", scenario, 1, 0, 1)
                    if number:
                        cold.append({"run": number, "sdk": sdk, "scenario": scenario, "wall_ns": result["wall_ns"], "first_request_ns": result["elapsed_ns"], "max_rss_bytes": result["max_rss_bytes"]})
        print("Cold starts done", file=sys.stderr)
        for number in range(1, ROUNDS + 1):
            for scenario, counts in scenarios.items():
                for concurrency in run.CONCURRENCY:
                    for sdk, client in clients.items():
                        result = server.run(client, "time", scenario, concurrency, **counts)
                        runs.append({"round": number, "sdk": sdk, "scenario": scenario, "concurrency": concurrency, **counts, **result})
            print(f"Round {number} of {ROUNDS} done", file=sys.stderr)
    return cold, runs


def tables(results):
    """The rows shown in the docs. Each number is a median."""
    def median(rows, value, **match):
        return statistics.median(value(r) for r in rows if all(r[k] == v for k, v in match.items()))

    sdks = list(dict.fromkeys(r["sdk"] for r in results["runs"]))
    speed, memory, cold = [], [], []
    for scenario in SCENARIOS:
        for concurrency in run.CONCURRENCY:
            match = {"scenario": scenario, "concurrency": concurrency}
            cells = [f"{median(results['runs'], lambda r: r['requests'] / r['elapsed_ns'] * 1e9, sdk=sdk, **match):,.0f}" for sdk in sdks]
            cells += [" / ".join(f"{median(results['runs'], lambda r: r[name] / 1000, sdk=sdk, **match):,.0f}" for name in ("p50_ns", "p95_ns")) for sdk in sdks]
            speed.append(f"| `{scenario}` | {concurrency} | " + " | ".join(cells) + " |")
        cells = [f"{median(results['runs'], lambda r: r['max_rss_bytes'] / 2**20, sdk=sdk, scenario=scenario, concurrency=c):,.1f}" for c in (1, 16) for sdk in sdks]
        memory.append(f"| `{scenario}` | " + " | ".join(cells) + " |")
    for scenario in COLD:
        cells = [f"{median(results['cold'], lambda r: r[name] / scale, sdk=sdk, scenario=scenario):,.1f}"
                 for name, scale in (("wall_ns", 1e6), ("first_request_ns", 1e6), ("max_rss_bytes", 2**20)) for sdk in sdks]
        cold.append(f"| `{scenario}` | " + " | ".join(cells) + " |")
    size = ["| " + " | ".join(f"{value / 1e6:,.1f}" for value in results["deployment_bytes"].values()) + " |"]
    return {"speed": speed, "memory": memory, "cold": cold, "size": size}


def main():
    python = "--python" in sys.argv[2:]
    if not python:
        check_tools()
    elif platform.python_version() != PYTHON:
        sys.exit(f"Expected Python {PYTHON}")
    with tempfile.TemporaryDirectory() as directory:
        directory = Path(directory)
        server = run.build_server(directory)
        if python:
            clients, sizes = build_python(directory)
            checked, scenarios = list(clients.values()), PYTHON_SCENARIOS
        else:
            clients, small_java, sizes = build(directory)
            # The small Java runtime is only measured for its size, but it must work.
            checked, scenarios = [*clients.values(), small_java], SCENARIOS
        run.check_answers(server, checked, SCENARIOS)
        print("All clients send and read the same content", file=sys.stderr)
        cold, runs = measure(server, clients, scenarios)
    if python:
        packages = dict(line.split("==") for line in (SOURCE / "python/requirements.txt").read_text().split())
        versions = {"tools": {"python": PYTHON}, "sdks": {"python": packages}}
    else:
        versions = {"tools": TOOLS, "sdks": sdk_versions()}
    results = {"environment": run.environment(), **versions, "rounds": ROUNDS, "deployment_bytes": sizes, "cold": cold, "runs": runs}
    for name, rows in tables(results).items():
        print(f"\n{name}", *rows, sep="\n")
    run.save(results, "-python" if python else "-sdks")


if __name__ == "__main__":
    main()
