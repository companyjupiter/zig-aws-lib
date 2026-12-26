"""Compare the public API with the last release, so that a breaking change is noticed and documented.

A change may break code only in a new minor version, and only if docs/upgrading.md names it, in both languages, under
the version in build.zig.zon.
With --save, write the list for that version instead. Do this when you prepare a release.
"""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
SAVED = ROOT / "tests/api"
VERSION = re.search(r'\.version = "([^"]+)"', (ROOT / "build.zig.zon").read_text())[1]
# Fields the library manages itself. Apps have no reason to use them.
INTERNAL = {f"{owner}.{name}" for owner, names in {
    "aws.Client": "error_arena test_port test_transport owner in_flight key_lock current_keys signed_keys endpointHost endpointFor origin",
    "core.client.EventStream": "client wait_limit deadline open req body buffer message ended failure",
    "instance.Pages": "client gpa args token state seen",
    "aws.CredentialCache": "mutex current generation refreshed_at failed_at failure",
    "aws.CredentialCache.Binding": "snapshot version",
    "aws.RoleProvider": "arena", "aws.SharedProfile": "arena", "aws.ContainerProvider": "arena",
    "aws.ImdsProvider": "arena session expires", "aws.SsoProvider": "arena storage session",
}.items() for name in names.split()}
# Errors are not part of the comparison, as docs/upgrading.md says.
ERRORS = re.compile(r'@typeInfo\(@typeInfo\(@TypeOf\(.*?\)\)\.@"fn"\.return_type\.\?\)\.error_union\.error_set!|error\{[^}]*\}!')
# A type in the list. One without a name of its own ends in {}, after the place that uses it.
TYPE = re.compile(r"[a-z]\w*(?:\.\w+(?:\{\})?)+")


def read(zig, source):
    """Return {name: (kind, type)} for everything that apps can reach."""
    with tempfile.TemporaryDirectory() as directory:
        options = Path(directory) / "options.zig"
        options.write_text("pub const loopback = false;")
        result = subprocess.run([zig, "run", "--cache-dir", str(Path(directory) / "cache"), "--dep", "aws", f"-Mroot={HERE / 'api.zig'}", "--dep", "transport",
                                 f"-Maws={source / 'root.zig'}", f"-Mtransport={options}"], text=True, capture_output=True, timeout=170)
    if result.returncode:
        sys.exit("Cannot read the public API\n" + result.stderr)
    rows = list(dict.fromkeys(tuple(ERRORS.sub("!", line).split("\t")) for line in result.stdout.splitlines()))
    # Name types by the shortest way to reach them, not by their file, so that code can move between files.
    names = {"root": "aws", "api.instances": "instance"}
    for wanted in (["type"], ["type", "field", "tag", "value"]):
        found = True
        while found:
            found = {}
            for kind, owner, name, *rest in (row for row in rows if row[0] in wanted and row[1] in names):
                # Types without a name, such as `struct { .. }` in a field, get the name of their place.
                for used in [rest[0]] if kind == "type" else re.findall(r"[\w.]+__(?:struct|enum|union)_\d+", rest[0]):
                    if used not in names and re.match(r"(core|services|protocol|api)\.", used):
                        found.setdefault(used, f"{names[owner]}.{name}" + "{}" * (kind != "type"))
            names.update(found)
    known = re.compile("|".join(re.escape(name) + r"(?![\w.])" for name in sorted(names, key=len, reverse=True) if name != "root"))
    # The compiler numbers the remaining unnamed types, and every change moves the numbers.
    rename = lambda text: re.sub(r"__(struct|enum|union)_\d+", r"__\1", known.sub(lambda match: names[match[0]], text))
    api = {}
    for kind, owner, *rest in rows:
        if owner.startswith("core.pages.Pages(") and owner not in names:
            continue  # instance.Pages stands for all of them.
        owner = names.get(owner) or rename(owner)
        if kind == "input":
            api[owner + " input"] = ("input", "")
        elif f"{owner}.{rest[0]}" not in INTERNAL:
            kind = "default" if rest[2:] == ["optional"] else kind
            api[f"{owner}.{rest[0]}"] = (kind, rename(rest[1]))
    return api


def load(path):
    return {name: (kind, kind_of) for kind, name, kind_of in (line.split("\t") for line in path.read_text().splitlines())}


def follow(old, new):
    """Rename types in the old list that apps could not name, if they moved or got a public name since."""
    while True:
        owners, moved = {name.rpartition(".")[0] for name in old}, {}
        for name, (_, text) in old.items():
            before, after = TYPE.findall(text), TYPE.findall(new.get(name, ("", ""))[1])
            if len(before) == len(after):
                moved.update((a, b) for a, b in zip(before, after) if a != b and a in owners and old.get(a, ("",))[0] != "type")
        if not moved:
            return old
        rename = lambda text: TYPE.sub(lambda m: next((moved[t] + m[0][len(t):] for t in moved if m[0] == t or m[0].startswith(t + ".")), m[0]), text)
        old = {rename(name): (kind, rename(text)) for name, (kind, text) in old.items()}


def breaks(old, new):
    """Yield (name, reason) for each change that can stop existing code from compiling."""
    old = follow(old, new)
    for name, (kind, text) in old.items():
        owner = name.rpartition(".")[0]
        if kind == "input" or owner in old and owner not in new:
            continue
        if name not in new:
            yield name, "is gone"
        elif new[name][1] != text:
            yield name, f"changed from {text} to {new[name][1]}"
        elif kind == "default" and new[name][0] == "field":
            yield name, "lost its default value"
    for name, (kind, _) in new.items():
        owner = name.rpartition(".")[0]
        # Apps create types that have an init function with it.
        if kind == "field" and name not in old and owner + " input" in old and owner + ".init" not in new:
            yield name, "is a new field without a default value, in a type that apps fill in"


def documented(version):
    """Names in the section about this version that both languages of the upgrade guide mention. None for a patch version."""
    if not version.endswith(".0"):
        return set()
    found = []
    for page in ("upgrading.md", "upgrading.ko.md"):
        section = re.search(rf"^## {re.escape(version)}$(.*?)(?=^## |\Z)", (ROOT / "docs" / page).read_text(encoding="utf-8"), re.M | re.S)
        found.append(set(re.findall(r"`([^`]+)`", section[1])) if section else set())
    return found[0] & found[1]


# Edits as (file in src, text, replacement), and the names that must be reported for all of them together.
CASES = (
    ([("services/sts/root.zig", "pub fn getCallerIdentity(", "fn getCallerIdentity("),
      ("services/sts/root.zig", "pub fn expiration(s: S)", "pub fn expiration(s: []u8)"),
      ("services/sqs/root.zig", "pub const Send = struct {", "pub const Send = struct { required: u8,"),
      ("core/typed.zig", "pub const DeleteMessage = struct {", "pub const DeleteMessage = struct { required: u8,"),
      ("core/typed.zig", ".s3_list => []const s3.Object,", ".s3_list => ?[]const s3.Object,")],
     {"aws.sts.getCallerIdentity", "aws.sts.expiration", "aws.sqs.Send.required", "aws.typed.DeleteMessage.required", "instance.response_s3_list"}),
    ([("services/sts/root.zig", "pub fn getCallerIdentity(", "pub fn extra() void {}\npub fn getCallerIdentity("),
      ("root.zig", "pub const Client = ", 'pub const Reply = @import("core/client.zig").Reply;\npub const Client = '),
      ("core/sigv4.zig", "service: S, out: []u8) error{NoSpaceLeft}!S {", "service: S, out: []u8) error{ NoSpaceLeft, Extra }!S {"),
      ("core/sso.zig", "storage: Arena,", "storage: Arena,\nextra: u8,"),
      ("core/client.zig", "buffer: [4096]u8 = undefined,\n    message", "buffer: [8192]u8 = undefined,\n    message")], set()),
)


def judge(zig, api, case):
    """Make the edits in a copy of the source. Return a message unless exactly the expected names are reported."""
    edits, expected = case
    with tempfile.TemporaryDirectory() as directory:
        source = Path(directory) / "src"
        shutil.copytree(ROOT / "src", source)
        for file, before, after in edits:
            path = source / file
            code = path.read_text()
            if code.count(before) != 1:
                return f"Stale API case: {file}: {before}"
            path.write_text(code.replace(before, after))
        names = {name for name, _ in breaks(api, read(zig, source))}
    return None if names == expected else f"API changes judged wrongly: missed {sorted(expected - names)}, reported by mistake {sorted(names - expected)}"


def main():
    zig = sys.argv[1]
    api = read(zig, ROOT / "src")
    text = "".join(f"{kind}\t{name}\t{kind_of}\n" for name, (kind, kind_of) in sorted(api.items()))
    release = VERSION.removesuffix("-dev")
    if "--save" in sys.argv:
        for path in SAVED.glob("*.txt"):
            path.unlink()
        (SAVED / f"{release}.txt").write_text(text)
        print(f"Saved {len(api)} names")
        return
    saved, = SAVED.glob("*.txt")
    if VERSION == release and (saved.stem != release or saved.read_text() != text):
        sys.exit(f"tests/api does not hold the API of {release}. Run python3 tests/integration/api.py zig --save")
    old = load(saved)
    problems = [f"  {name} {reason}" for name, reason in breaks(old, api) if name not in documented(release)]
    if problems:
        way = f"explain them under {release} in docs/upgrading.md and docs/upgrading.ko.md" if release.endswith(".0") else f"plan a new minor version, because {release} is a patch"
        sys.exit(f"These changes since {saved.stem} can break code. Undo them, or {way}:\n" + "\n".join(problems))
    with ThreadPoolExecutor(2) as pool:
        wrong = list(filter(None, pool.map(lambda case: judge(zig, api, case), CASES)))
    if wrong:
        sys.exit("\n".join(wrong))
    print(f"{len(api)} public names are compatible with {saved.stem}, and test changes were detected")


if __name__ == "__main__":
    main()
