"""List byte-identical files using a saved GitHub recursive tree response.

An inventory is a starting point for manual review. Modified files and assets
can still require attribution even when there are no exact source matches.
"""
import argparse
from collections import defaultdict
import json
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[2]
EXTENSIONS = {".qml", ".js", ".frag", ".vert", ".lua", ".sh", ".py", ".c", ".cpp", ".h"}


def inventory(snapshot, revision, *, repository=False, all_files=False):
    if snapshot.get("truncated") is not False:
        raise ValueError("A complete recursive tree is required")
    source = defaultdict(list)
    for item in snapshot["tree"]:
        if item["type"] == "blob" and item.get("mode") != "120000":
            source[item["sha"]].append(item["path"])
    matches = {}
    scope = [] if repository else ["shell"]
    extensions = EXTENSIONS | {".qsb"} if repository else EXTENSIONS
    listing = subprocess.check_output(
        ["git", "ls-tree", "-rz", "--full-tree", revision, "--", *scope], cwd=ROOT
    )
    for record in listing.split(b"\0"):
        if not record:
            continue
        info, name = record.split(b"\t", 1)
        mode, kind, oid = info.decode().split()
        path = name.decode()
        if kind != "blob" or mode == "120000" or oid not in source:
            continue
        if all_files or Path(path).suffix.lower() in extensions:
            matches[path] = source[oid]
    return {"reference": snapshot["sha"], "revision": revision, "count": len(matches), "matches": matches}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("snapshot", type=Path, help="GitHub tree JSON saved with recursive=1")
    parser.add_argument("--revision", default="HEAD", help="local commit to review")
    parser.add_argument("--repository", action="store_true",
                        help="Include test fixtures, other source directories and compiled Qt shaders")
    parser.add_argument("--all-files", action="store_true",
                        help="Include artwork, notices and other regular files within the selected scope")
    args = parser.parse_args()
    revision = subprocess.check_output(
        ["git", "rev-parse", "--verify", "--end-of-options", args.revision + "^{commit}"],
        cwd=ROOT, text=True
    ).strip()
    result = inventory(json.loads(args.snapshot.read_text()), revision,
                       repository=args.repository, all_files=args.all_files)
    print(json.dumps(result, indent=2))


if __name__ == "__main__":
    main()
