"""Compile every Zig block in the docs, compare the two languages and check the list of untyped calls."""
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import textwrap

ROOT = Path(__file__).resolve().parents[2]
BLOCK = re.compile(r"^( *)```zig[^\n]*\n(.*?)^\1```$", re.M | re.S)
# What a block may use without declaring it, as if it were in the middle of an app.
NAMES = {
    "a": "std.mem.Allocator", "gpa": "std.mem.Allocator", "io": "std.Io", "init": "std.process.Init",
    "client": "aws.Client", "bucket": "aws.s3.Bucket", "chain": "aws.CredentialChain",
    "dir": "std.Io.Dir", "file": "std.Io.File", "digest": "[32]u8", "backup_arn": "[]const u8",
    "b": "*std.Build", "exe": "*std.Build.Step.Compile", "target": "std.Build.ResolvedTarget", "optimize": "std.builtin.OptimizeMode",
}
FUNCTIONS = {"processJob": "fn processJob(_: []const u8) !void {}", "backupStatus": "fn backupStatus(_: []const u8, _: *aws.Client, _: std.mem.Allocator) !aws.wait.Status { return .ready; }"}
IMPORTS = 'const std = @import("std");\nconst aws = @import("aws");\n'
# How the docs name the public functions of a source file. Files that apps cannot reach have no name.
PREFIXES = {"core/client": "Client.", "core/pages": "aws.", "core/wait": "aws.wait.", "core/sigv4": "sigv4.", "services/dynamodb/mapper": "dynamodb.mapper.",
            "services/dynamodb/table": "TypedTable.", "protocol/json": None, "services/s3/parallel": None}
LISTS = {"docs/client.md": "### Calls without fixed types", "docs/client.ko.md": "### 타입이 고정되지 않은 호출"}


def pages():
    # .github/mkdocs_hook.py generates docs/services/ from the source and the examples.
    files = [*ROOT.glob("*.md"), *ROOT.glob("docs/*.md"), *ROOT.glob("example/**/*.md")]
    return {str(p.relative_to(ROOT)): p.read_text(encoding="utf-8") for p in sorted(files)}


def blocks(text):
    found = [(text[:m.start()].count("\n") + 2, textwrap.dedent(m[2])) for m in BLOCK.finditer(text)]
    if len(found) != text.count("```zig"):
        sys.exit("A Zig block has no matching end")
    return found


def wrap(code):
    """Turn a block into a file. Blocks without a main function become the body of one."""
    if "pub fn main(" in code:
        return code + "comptime {\n    _ = &main;\n}\n"
    functions = re.findall(r"^fn .*?^}\n", code, re.M | re.S)
    body = re.sub(r"^fn .*?^}\n", "", code, flags=re.M | re.S)
    declared = re.findall(r"^(?:const|var) (\w+)", body, re.M)
    used = lambda name: re.search(rf"(?<![\w.]){name}\b", body)
    functions += [text for name, text in FUNCTIONS.items() if used(name) and f"fn {name}(" not in code]
    given = "".join(f"    var {name}: {kind} = undefined;\n    _ = &{name};\n" for name, kind in NAMES.items() if used(name) and name not in declared)
    uses = "".join(f"    _ = &{name};\n" for name in declared)
    checks = "".join(f"    _ = &{name};\n" for name in ["block", *re.findall(r"^fn (\w+)", "".join(functions), re.M)])
    return f"{IMPORTS}{''.join(functions)}fn block() !void {{\n{given}{body}{uses}}}\ncomptime {{\n{checks}}}\n"


def build(zig, texts):
    """Compile all blocks at once. Each becomes a file named after its page and line."""
    with tempfile.TemporaryDirectory() as directory:
        base, imports, count = Path(directory), "", 0
        for page, text in texts.items():
            for line, code in blocks(text):
                if include := re.fullmatch(r'\s*--8<-- "(example/.+\.zig)"\s*', code):
                    # `zig build examples` compiles these files.
                    if f'@import("{include[1].removeprefix("example/")}")' not in (ROOT / "example/catalog.zig").read_text():
                        sys.exit(f"{page}:{line}: {include[1]} is not in example/catalog.zig")
                    continue
                name = re.sub(r"\W", "_", page) + f"_line_{line}.zig"
                (base / name).write_text(wrap(code), encoding="utf-8")
                imports += f'    _ = @import("{name}");\n'
                count += 1
        # std.Build reads the package list from the root file.
        (base / "root.zig").write_text("pub const dependencies = struct {\n    pub const packages = struct {};\n    pub const root_deps: []const struct { []const u8, []const u8 } = &.{};\n};\ncomptime {\n" + imports + "}\n")
        (base / "options.zig").write_text("pub const loopback = false;")
        result = subprocess.run([zig, "build-obj", "-fno-emit-bin", "--dep", "aws", "-Mroot=root.zig", "--dep", "transport", f"-Maws={ROOT / 'src/root.zig'}", "-Mtransport=options.zig"],
                                cwd=base, text=True, capture_output=True, timeout=150)
        return count, result


def check_languages(texts):
    code = lambda text: [re.sub(r"\s+// .*", "", block) for _, block in blocks(text)]
    for page, text in texts.items():
        korean = page.replace(".md", ".ko.md")
        if korean in texts and code(text) != code(texts[korean]):
            sys.exit(f"The Zig blocks of {page} and {korean} differ")


def untyped():
    """Names of the public functions that take `anytype`."""
    names = set()
    for path in sorted((ROOT / "src").rglob("*.zig")):
        code = path.read_text(encoding="utf-8").split('\ntest "')[0]
        for match in re.finditer(r"^ *pub (?:inline )?fn (\w+)\(", code, re.M):
            end, depth = match.end(), 1
            while depth:
                depth += {"(": 1, ")": -1}.get(code[end], 0)
                end += 1
            if not re.search(r"\banytype\b", code[match.end():end]):
                continue
            module = path.relative_to(ROOT / "src").with_suffix("").as_posix()
            service = re.fullmatch(r"services/(\w+)/root", module)
            if not service and module not in PREFIXES:
                sys.exit(f"Name {module} in PREFIXES of tests/integration/docs.py")
            prefix = f"{service[1]}." if service else PREFIXES[module]
            if prefix is not None:
                names.add(prefix + match[1])
    return names


def check_list(texts, names):
    for page, heading in LISTS.items():
        section = texts[page].split(heading + "\n", 1)
        if len(section) != 2:
            sys.exit(f"{page} has no section {heading}")
        rows = [row.split("|")[1] for row in re.split(r"^##", section[1], flags=re.M)[0].splitlines() if row.startswith("| `")]
        listed = set(re.findall(r"`([\w.]+)`", " ".join(rows)))
        if listed != names:
            sys.exit(f"{page}, {heading}: missing {sorted(names - listed)}, outdated {sorted(listed - names)}")


def main():
    texts, names = pages(), untyped()
    check_languages(texts)
    check_list(texts, names)
    count, result = build(sys.argv[1], texts)
    if result.returncode:
        sys.exit("A block in the docs does not compile. The file name gives its page and line.\n" + result.stderr)
    # A misspelled field has to fail, or the blocks were not compiled at all.
    page = "docs/client.md"
    broken = texts[page].replace(".ConsistentRead = true", ".ConsistentRaed = true", 1)
    if broken == texts[page] or "ConsistentRaed" not in build(sys.argv[1], {page: broken})[1].stderr:
        sys.exit("A misspelled field in the docs was not detected")
    print(f"{count} Zig blocks compiled, both languages match and {len(names)} untyped calls are listed")


main()
