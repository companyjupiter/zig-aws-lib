"""Measure the library against a local server, or check that the benchmark still works.

run.py ZIG           Check every answer, measure, save the raw results and print the tables.
run.py ZIG --check   Check every answer once, and compare the tables in the docs with the saved results.
"""
from datetime import date
from pathlib import Path
import json
import os
import platform
import statistics
import subprocess
import sys
import tempfile
import time
import urllib.request

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
ZIG = sys.argv[1] if len(sys.argv) > 1 else "zig"
MODES = ["ReleaseFast", "ReleaseSmall"]
SMALL, LARGE = {"warmup": 480, "requests": 4800}, {"warmup": 48, "requests": 480}
SCENARIOS = {
    "http_get_1k": SMALL, "s3_get_1k": SMALL, "s3_get_1m": LARGE, "s3_put_1m": LARGE,
    "sqs_send": SMALL, "sqs_receive_10": SMALL, "dynamodb_get": SMALL, "dynamodb_put": SMALL,
}
CONCURRENCY = [1, 4, 16]
ROUNDS = 5


def build_server(directory, *target):
    output = directory / "server"
    subprocess.run([ZIG, "build-exe", "-OReleaseFast", *target, f"-femit-bin={output}", HERE / "server.zig"], check=True, cwd=directory)
    return output


def build(directory, mode, loopback, *target, tls=False):
    options = directory / f"options-{loopback}-{tls}.zig"
    options.write_text(f"pub const loopback = {str(loopback).lower()};\npub const tls = {str(tls).lower()};\n")
    output = directory / "-".join(["client", mode, "tls" if tls else "local" if loopback else "https", *target])
    subprocess.run([ZIG, "build-exe", "-O" + mode, "-fstrip", *target, f"-femit-bin={output}", "--dep", "aws", f"-Mroot={HERE / 'client.zig'}",
                    "--dep", "transport", f"-Maws={ROOT / 'src/root.zig'}", f"-Mtransport={options}"], check=True, cwd=directory)
    return output


class Server:
    def __init__(self, binary, *args):
        self.process = subprocess.Popen([binary, *args], stdout=subprocess.PIPE, text=True)
        self.port = self.process.stdout.readline().strip()

    def __enter__(self):
        return self

    def __exit__(self, *_):
        self.process.kill()
        self.process.wait()

    def run(self, client, mode, scenario, concurrency, warmup, requests, target=None, env=None):
        """Run one client process. Return its result, its peak resident memory and its processor time."""
        command = [*client, mode, scenario, target or self.port, str(concurrency), str(warmup), str(requests)]
        started = time.monotonic_ns()
        process = subprocess.Popen(command, stdout=subprocess.PIPE, text=True, env=env)
        output = process.stdout.read()
        _, status, usage = os.wait4(process.pid, 0)
        wall = time.monotonic_ns() - started
        process.returncode = os.waitstatus_to_exitcode(status)
        if process.returncode:
            sys.exit(f"{scenario} failed in {mode} mode")
        with urllib.request.urlopen(f"http://127.0.0.1:{self.port}/stats") as reply:
            stats = json.load(reply)
        # A retry or a rejected request would make the numbers wrong.
        if stats != {"requests": warmup + requests, "rejected": 0}:
            sys.exit(f"{scenario}: unexpected requests {stats}")
        rss = usage.ru_maxrss * (1 if sys.platform == "darwin" else 1024)
        return json.loads(output) | {"wall_ns": wall, "max_rss_bytes": rss, "cpu_ns": round((usage.ru_utime + usage.ru_stime) * 1e9)}


def check_answers(server_binary, clients, scenarios=SCENARIOS):
    with Server(server_binary, "verify") as server:
        for client in clients:
            for scenario in scenarios:
                for concurrency in (1, 4):
                    server.run(client, "check", scenario, concurrency, 4, 8)


def command_output(*command):
    try:
        return subprocess.run(command, capture_output=True, text=True, check=True, cwd=ROOT).stdout.strip()
    except (OSError, subprocess.CalledProcessError):
        return ""


def environment():
    if sys.platform == "darwin":
        cpu = command_output("sysctl", "-n", "machdep.cpu.brand_string")
        system = "macOS " + platform.mac_ver()[0]
    else:
        lines = Path("/proc/cpuinfo").read_text().splitlines()
        cpu = next((line.split(": ", 1)[1] for line in lines if line.startswith("model name")), "unknown")
        system = f"{platform.system()} {platform.release()}"
    return {
        "date": date.today().isoformat(), "system": system, "machine": platform.machine(), "cpu": cpu, "logical_cpus": os.cpu_count(),
        "memory_bytes": os.sysconf("SC_PAGE_SIZE") * os.sysconf("SC_PHYS_PAGES"),
        "zig": command_output(ZIG, "version"), "commit": command_output("git", "rev-parse", "HEAD"),
        "library_changes": bool(command_output("git", "status", "--porcelain", "--", "src")),
    }


def measure(server_binary, clients, sizes):
    runs, allocations = [], []
    with Server(server_binary) as server:
        for mode, client in clients.items():
            for scenario in SCENARIOS:
                counted = server.run(client, "count", scenario, 1, 20, 100)
                allocations.append({"mode": mode, "scenario": scenario, "requests": 100, "allocations": counted["allocations"], "allocated_bytes": counted["allocated_bytes"]})
        # Every round visits every case, so slow changes of the machine affect them all.
        for number in range(1, ROUNDS + 1):
            for scenario, counts in SCENARIOS.items():
                for concurrency in CONCURRENCY:
                    for mode, client in clients.items():
                        result = server.run(client, "time", scenario, concurrency, **counts)
                        runs.append({"round": number, "mode": mode, "scenario": scenario, "concurrency": concurrency, **counts, **result})
            print(f"Round {number} of {ROUNDS} done", file=sys.stderr)
    return {"environment": environment(), "rounds": ROUNDS, "binary_bytes": sizes, "allocations": allocations, "runs": runs}


def baseline_tables(results):
    """The rows shown in the docs. Each number is the median of the rounds."""
    speed, memory = [], []
    for scenario in SCENARIOS:
        for concurrency in CONCURRENCY:
            cells = []
            for mode in MODES:
                runs = [r for r in results["runs"] if (r["mode"], r["scenario"], r["concurrency"]) == (mode, scenario, concurrency)]
                rate = [r["requests"] / r["elapsed_ns"] * 1e9 for r in runs]
                middle = statistics.median(rate)
                p50, p95 = (statistics.median(r[name] for r in runs) / 1000 for name in ("p50_ns", "p95_ns"))
                cells += [f"{middle:,.0f} ({min(rate):,.0f}–{max(rate):,.0f})", f"{p50:,.0f}", f"{p95:,.0f}"]
            speed.append(f"| `{scenario}` | {concurrency} | " + " | ".join(cells) + " |")
        cells = []
        for concurrency in CONCURRENCY:
            for mode in MODES:
                rss = [r["max_rss_bytes"] for r in results["runs"] if (r["mode"], r["scenario"], r["concurrency"]) == (mode, scenario, concurrency)]
                cells.append(f"{statistics.median(rss) / 2**20:.1f}")
        for mode in MODES:
            row = next(r for r in results["allocations"] if (r["mode"], r["scenario"]) == (mode, scenario))
            if mode == MODES[0]:
                cells += [f"{row['allocations'] / row['requests']:.0f}", f"{row['allocated_bytes'] / row['requests'] / 1024:,.1f}"]
        memory.append(f"| `{scenario}` | " + " | ".join(cells) + " |")
    sizes = ["| " + " | ".join(f"{results['binary_bytes'][mode]:,}" for mode in MODES) + " |"]
    return {"speed": speed, "memory": memory, "size": sizes}


def save(results, name="", system=sys.platform):
    env = results["environment"]
    path = HERE / "results" / f"{env['date']}-{system}-{env['machine']}-{env['commit'][:8]}{name}.json"
    path.parent.mkdir(exist_ok=True)
    rows = {k: v for k, v in results.items() if isinstance(v, list)}
    head = json.dumps({k: v for k, v in results.items() if k not in rows}, indent=2)[:-2]
    lists = ",\n".join(f'  "{k}": [\n' + ",\n".join("    " + json.dumps(row) for row in v) + "\n  ]" for k, v in rows.items())
    path.write_text(f"{head},\n{lists}\n}}\n")
    print(f"\nSaved {path.relative_to(ROOT)}")


def check_docs():
    import compare
    import linux
    pages = (("benchmarks", "[0-9a-f]", baseline_tables), ("benchmarks", "-tls", linux.library_tables),
             ("sdk-comparison", "-sdks", compare.tables), ("sdk-comparison", "-python", compare.tables),
             ("sdk-comparison", "-tls", linux.sdk_tables))
    for page, kind, tables in [(name + end, *rest) for name, *rest in pages for end in (".md", ".ko.md")]:
        text = (ROOT / "docs" / page).read_text()
        saved = [p for p in sorted((HERE / "results").glob(f"*{kind}.json")) if p.name in text]
        if not saved:
            sys.exit(f"docs/{page} names no saved results ({kind})")
        # A page can also link earlier results. The first one it names is current.
        current = min(saved, key=lambda p: text.index(p.name))
        shown = set(text.splitlines())
        for rows in tables(json.loads(current.read_text())).values():
            for row in rows:
                if row not in shown:
                    sys.exit(f"docs/{page} does not match {current.name}: missing\n{row}")


def main():
    quick = "--check" in sys.argv[2:]
    with tempfile.TemporaryDirectory() as directory:
        directory = Path(directory)
        server = build_server(directory)
        clients = {mode: [build(directory, mode, True)] for mode in (MODES[:1] if quick else MODES)}
        check_answers(server, clients.values())
        if quick:
            with Server(server) as plain:
                for mode in ("time", "count"):
                    plain.run(clients[MODES[0]], mode, "s3_get_1k", 4, 8, 40)
            check_docs()
            print("Benchmark answers are correct and the docs match the saved results")
            return
        sizes = {mode: build(directory, mode, False).stat().st_size for mode in MODES}
        results = measure(server, clients, sizes)
    for name, rows in baseline_tables(results).items():
        print(f"\n{name}", *rows, sep="\n")
    save(results)


if __name__ == "__main__":
    main()
