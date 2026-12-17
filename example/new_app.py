"""Create a standalone Zig consumer linked to this checkout."""
import argparse
import json
import os
from pathlib import Path
import re
import shutil

examples = Path(__file__).resolve().parent
template = examples / "application"
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("operation", help="service/operation, for example sqs/send_message")
parser.add_argument("directory", type=Path, help="new directory outside the library")
args = parser.parse_args()
if not re.fullmatch("[a-z0-9_]+/[a-z0-9_]+", args.operation):
    parser.error("expected service/operation")
source = examples / (args.operation + ".zig")
if f'@import("{args.operation}.zig")' not in (examples / "catalog.zig").read_text():
    parser.error("unknown operation, see example/README.md")
dest = args.directory.resolve()
if dest.exists() or examples.parent in dest.parents:
    parser.error("choose a new directory outside the library")
relative = Path(os.path.relpath(examples.parent, dest)).as_posix()
manifest = (template / "build.zig.zon").read_text()
dest.mkdir(parents=True)
(dest / "src").mkdir()
(dest / "build.zig.zon").write_text(manifest.replace('"../.."', json.dumps(relative, ensure_ascii=False)))
for name in ("build.zig", "src/main.zig"):
    shutil.copyfile(template / name, dest / name)
shutil.copyfile(source, dest / "src/operation.zig")
print(f"Created {dest}. Review src/operation.zig before using --live.")
