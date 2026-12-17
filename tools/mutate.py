"""Run one targeted production mutation per named Zig test, outside the checkout."""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import re
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
# Unique test prefix, source module, original expression, replacement.
CASES = [
    ("SSM parameter", "ssm", "std.mem.eql(u8, requested, received)", "std.mem.startsWith(u8, received, requested)"),
    ("region and endpoint", "s3", "key.len == 0 or key.len > 1024", "key.len > 1024"),
    ("S3 GET", "sigv4", "0123456789ABCDEF", "0123456789abcdef"),
    ("raw key reduction", "sigv4", "secret.len > seed.len", "secret.len >= seed.len"),
    ("prepared headers", "sigv4", "access_key, scope, names, digest", "access_key, scope, digest, names"),
    ("service-specific", "iam", '"DBUser"', '"User"'),
    ("serverless resource", "iam", "ResourceType=ServerlessCache&User", "User"),
    ("symmetric decrypt", "kms", "!std.mem.eql(u8, key_arn, r.KeyId)", "std.mem.eql(u8, key_arn, r.KeyId)"),
    ("secret responses", "secretsmanager", "== (r.SecretBinary", "!= (r.SecretBinary"),
    ("service errors", "client", "ModelErrorException,", "ModelException,"),
    ("a complete URL", "s3", 'tag(xml, "NextContinuationToken")', 'tag(xml, "ContinuationToken")'),
    ("AWS S3 query", "s3", "ttl > 604800", "ttl > 604801"),
    ("STS validates", "sts", "hour > 23", "hour > 24"),
    ("query response", "query", "found != null", "found == null"),
    ("XML 기본", "xml", "return a.value;", "return a.local;"),
    ("XML 네임스페이스", "xml", ".ns_uri = el_ns,", ".ns_uri = qn.prefix,"),
    ("XML 미접두", "xml", "a.ns_uri, ns)", "a.ns_uri, ns) or ns.len != 0"),
    ("XML 엔티티", "xml", "append(self.arena, '>')", "append(self.arena, '<')"),
    ("XML 보안: DOCTYPE", "xml", "return Error.DoctypeForbidden;", "return Error.MalformedXml;"),
    ("XML 보안: 미정의", "xml", "return Error.UnknownEntity;", "return Error.MalformedXml;"),
    ("XML 견고", "xml", "return Error.NoRoot;", "return Error.MalformedXml;"),
    ("XML XML선언", "xml", "self.pos += 9;", "self.pos += 8;"),
    ("XML 깊이", "xml", "return Error.DepthExceeded;", "return Error.XmlLimitExceeded;"),
    ("EC2 reads", "ec2", '"nextToken"', '"NextToken"'),
    ("DynamoDB request", "dynamodb", "options.Limit > 100", "options.Limit > 101"),
    ("model ID", "bedrock", "model_id, false", "model_id, true"),
    ("exclusive calendar", "costexplorer", "day <= std.time", "day < std.time"),
]


def run(sources):
    with tempfile.TemporaryDirectory() as directory:
        for name, source in sources.items():
            (Path(directory) / name).write_text(source, encoding="utf-8")
        return subprocess.run(
            [sys.argv[1] if len(sys.argv) > 1 else "zig", "test", "--dep", "transport",
             "-Mroot=root.zig", "-Mtransport=options.zig"],
            cwd=directory, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            encoding="utf-8", timeout=180,
        )


def main():
    sources = {p.name: p.read_text(encoding="utf-8") for p in ROOT.glob("*.zig")}
    sources["options.zig"] = "pub const loopback = false;"
    baseline = run(sources)
    if baseline.returncode:
        sys.exit(baseline.stdout)
    names = re.findall(r"^\d+/\d+ (.+?\.test\..+?)\.\.\.OK$", baseline.stdout, re.M)
    if f"All {len(names)} tests passed." not in baseline.stdout:
        sys.exit("Unexpected test output or skipped test: " + baseline.stdout)
    pending = set(names)
    jobs = []
    for prefix, module, old, new in CASES:
        matches = [n for n in names if ".test." + prefix in n]
        if len(matches) != 1 or matches[0] not in pending:
            sys.exit("Missing, ambiguous or duplicate test: " + prefix)
        name = matches[0]
        pending.remove(name)
        file = module + ".zig"
        code, separator, tests = sources[file].partition('\ntest "')
        if code.count(old) != 1 or old == new:
            sys.exit("Stale mutation: " + name)
        jobs.append((name, {**sources, file: code.replace(old, new) + separator + tests}))
    if pending:
        sys.exit("Missing mutations: " + str(sorted(pending)))

    def check(job):
        name, mutant = job
        result = run(mutant)
        # Zig may print assertion diagnostics between the test name and FAIL.
        sections = re.split(r"(?m)^\d+/\d+ ", result.stdout)
        detected = any(part.startswith(name + "...") and "FAIL (" in part for part in sections)
        if result.returncode != 1 or not detected or not re.search(r"\d+ passed; 0 skipped; [1-9]\d* failed\.", result.stdout):
            return f"Mutation not detected by {name} or invalid run:\n{result.stdout}"
        print("Detected:", name, flush=True)

    with ThreadPoolExecutor(max_workers=3) as pool:
        errors = list(filter(None, pool.map(check, jobs)))
    if errors:
        sys.exit("\n".join(errors))
    print(f"{len(jobs)}/{len(jobs)} targeted mutations detected")


if __name__ == "__main__":
    main()
