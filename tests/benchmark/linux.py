"""Measure the library and the AWS SDK for Go v2 on Linux, with and without TLS.

linux.py ZIG IMAGE   Build here for arm64 Linux and measure in a container without a network.
                     Needs Docker and the Go version in compare.TOOLS. IMAGE is for arm64
                     Linux and has Python 3 and CA certificates.
"""
from pathlib import Path
import json
import os
import statistics
import subprocess
import sys
import tempfile

import compare
import run

TARGET = ["-target", "aarch64-linux-musl"]
# Without a processor, Zig builds for any arm64 one and leaves out its AES and SHA instructions.
CPU = "-mcpu=neoverse_n1"
CERTIFICATES = "/etc/ssl/certs/ca-certificates.crt"
SMALL, LARGE = {"warmup": 4800, "requests": 19200}, {"warmup": 480, "requests": 960}
SCENARIOS = {name: LARGE if name.endswith("1m") else SMALL for name in compare.SCENARIOS}
CONCURRENCY = [1, 16]
ROUNDS = 5
COLD_RUNS = 20
# direct: straight to the server. proxy and tls: through the proxy, which only adds TLS in the second.
CLIENTS = {"direct": ["Zig", "Go", "Go, GOGC=400"], "proxy": ["Zig"], "tls": ["Zig", "Go", "Go, GOGC=400"]}
GENERIC = "Zig, no -mcpu"


def build(directory):
    run.build_server(directory, *TARGET, CPU)
    for path, tls in (("local", False), ("tls", True)):
        run.build(directory, "ReleaseFast", True, *TARGET, CPU, tls=tls).rename(directory / f"zig-{path}")
        run.build(directory, "ReleaseFast", True, *TARGET, tls=tls).rename(directory / f"generic-{path}")
    env = os.environ | {"CGO_ENABLED": "0", "GOOS": "linux", "GOARCH": "arm64"}
    for name, source in (("go", compare.SOURCE / "go"), ("proxy", run.HERE / "proxy")):
        subprocess.run(["go", "build", "-trimpath", "-ldflags=-s -w", "-o", directory / name, "."], check=True, cwd=source, env=env)


class Setup:
    """The server and both proxies. Stop them with the process."""
    def __init__(self, directory, *args):
        self.directory = directory
        self.server = run.Server(directory / "server", *args)
        self.targets = {"direct": self.server.port, "proxy": self.start("plain"), "tls": self.start("tls", CERTIFICATES)}

    def start(self, mode, *args):
        process = subprocess.Popen([self.directory / "proxy", mode, self.server.port, *args], stdout=subprocess.PIPE, text=True)
        return process.stdout.readline().strip()

    def run(self, path, client, mode, scenario, concurrency, warmup, requests):
        env = {"GOGC": "400"} if "GOGC" in client else {}
        name = "go" if client.startswith("Go") else ("generic-" if client == GENERIC else "zig-") + ("tls" if path == "tls" else "local")
        target = self.targets[path]
        if name == "go" and path == "tls":
            target = f"https://localhost:{target}"
        result = self.server.run([self.directory / name], mode, scenario, concurrency, warmup, requests, target, env)
        # Linux carries over the peak of the Python process that starts the client.
        del result["max_rss_bytes"]
        return result


def measure(directory):
    """Runs in the container and prints the results."""
    setup = Setup(directory, "verify")
    for path, clients in CLIENTS.items():
        for client in [*clients, GENERIC]:
            for scenario in SCENARIOS:
                setup.run(path, client, "check", scenario, 4, 4, 8)
    print("All clients send and read the same content", file=sys.stderr)
    setup = Setup(directory)
    cold, runs = [], []
    for number in range(COLD_RUNS + 1):
        for path, clients in CLIENTS.items():
            for client in clients:
                result = setup.run(path, client, "time", "dynamodb_get", 1, 0, 1)
                if number:
                    cold.append({"run": number, "path": path, "client": client, "wall_ns": result["wall_ns"], "first_request_ns": result["elapsed_ns"]})
    for number in range(1, ROUNDS + 1):
        for scenario, counts in SCENARIOS.items():
            for concurrency in CONCURRENCY:
                for path, clients in CLIENTS.items():
                    generic = [GENERIC] if counts == LARGE and path != "proxy" else []
                    for client in [*clients, *generic]:
                        runs.append({"round": number, "path": path, "client": client, "scenario": scenario, "concurrency": concurrency, **counts,
                                     **setup.run(path, client, "time", scenario, concurrency, **counts)})
        print(f"Round {number} of {ROUNDS} done", file=sys.stderr)
    print(json.dumps({"kernel": os.uname().release, "cpus": os.cpu_count(), "cold": cold, "runs": runs}))


def median(rows, value, **match):
    return statistics.median(value(r) for r in rows if all(r[k] == v for k, v in match.items()))


def rate(row):
    return row["requests"] / row["elapsed_ns"] * 1e9


def processor(row):
    """Microseconds of processor time of the client for each request, warm-up included."""
    return row["cpu_ns"] / (row["warmup"] + row["requests"]) / 1000


def cases():
    return [(f"| `{s}` | {c} | ", {"scenario": s, "concurrency": c}) for s in SCENARIOS for c in CONCURRENCY]


def library_tables(results):
    """The rows in benchmarks.md. Each number is a median."""
    runs, cold = results["runs"], results["cold"]
    speed, generic = [], []
    for head, match in cases():
        direct, proxy, tls = ({"client": "Zig", "path": path, **match} for path in ("direct", "proxy", "tls"))
        cells = [f"{median(runs, rate, **direct):,.0f}", " / ".join(f"{median(runs, lambda r: r[name] / 1000, **direct):,.0f}" for name in ("p50_ns", "p95_ns"))]
        cells += [f"{median(runs, rate, **path):,.0f}" for path in (proxy, tls)] + [f"{median(runs, processor, **path):,.0f}" for path in (proxy, tls)]
        speed.append(head + " | ".join(cells) + " |")
        if SCENARIOS[match["scenario"]] == LARGE:
            cells = [f"{median(runs, rate, client=client, path=path, **match):,.0f}" for path in ("direct", "tls") for client in ("Zig", GENERIC)]
            generic.append(head + " | ".join(cells) + " |")
    first = ["| " + " | ".join(f"{median(cold, lambda r: r['first_request_ns'] / 1e6, client='Zig', path=path):,.1f}" for path in CLIENTS) + " |"]
    return {"linux speed": speed, "linux without -mcpu": generic, "linux first request": first}


def sdk_tables(results):
    """The rows in sdk-comparison.md. Each number is a median."""
    runs, cold = results["runs"], results["cold"]
    tables = {}
    for path in ("direct", "tls"):
        tables[f"linux {path}"] = [
            head + " | ".join(f"{median(runs, value, client=client, path=path, **match):,.0f}" for value in (rate, processor) for client in CLIENTS[path]) + " |"
            for head, match in cases()]
    tables["linux first request"] = [
        f"| {label} | " + " | ".join(f"{median(cold, lambda r: r['first_request_ns'] / 1e6, client=client, path=path):,.1f}" for client in ("Zig", "Go")) + " |"
        for label, path in (("HTTP", "direct"), ("HTTPS", "tls"))]
    return tables


def main():
    compare.check_tools("go")
    with tempfile.TemporaryDirectory(dir=os.environ.get("TMPDIR")) as directory:
        build(Path(directory).resolve())
        output = subprocess.run(
            ["docker", "run", "--rm", "--network", "none", "-v", f"{run.ROOT}:/repo:ro", "-v", f"{Path(directory).resolve()}:/work", "--entrypoint", "python3",
             sys.argv[2], "-B", "/repo/tests/benchmark/linux.py", "--inside", "/work"], check=True, stdout=subprocess.PIPE, text=True).stdout
    measured = json.loads(output)
    env = run.environment()
    env |= {"system": f"Linux {measured['kernel']}, container on {env['system']}", "logical_cpus": measured["cpus"]}
    results = {"environment": env, "go": {"version": compare.TOOLS["go"], "sdk": compare.sdk_versions()["go"]}, "rounds": ROUNDS, "cold": measured["cold"], "runs": measured["runs"]}
    for tables in (library_tables, sdk_tables):
        for name, rows in tables(results).items():
            print(f"\n{name}", *rows, sep="\n")
    run.save(results, "-tls", "linux")


if __name__ == "__main__":
    measure(Path(sys.argv[2])) if sys.argv[1] == "--inside" else main()
