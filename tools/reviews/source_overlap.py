"""Rank source pairs for manual review. Read pinned Git blobs without network access."""
import argparse
from collections import Counter, defaultdict
import json
from pathlib import Path
import re
import subprocess

from source_inventory import ROOT

SUFFIXES = (".qml", ".js", ".py", ".frag", ".lua")
PROJECTS = re.compile(r"lickintosh|quickintosh|liquintosh|macshell|maclock", re.I)


def blocks(text):
    lines = [re.sub(r"\s+", "", line) for line in PROJECTS.sub("project", text).splitlines()
             if len(line.strip()) > 14 and not line.strip().startswith(("//", "import ", "#"))]
    return set(zip(lines, lines[1:], lines[2:]))


def git(*args, data=None):
    return subprocess.check_output(["git", *args], cwd=ROOT, input=data)


def read_source(oid, cache):
    if not re.fullmatch("[0-9a-f]{40}", oid):
        raise ValueError("Invalid blob ID")
    if cache and (cache / oid).is_file():
        content = (cache / oid).read_bytes()
        if git("hash-object", "--stdin", data=content).decode().strip() != oid:
            raise ValueError(f"Wrong content for {oid}")
    else:
        content = git("--no-lazy-fetch", "cat-file", "blob", oid)
    return content.decode("utf-8", "replace")


def rank(snapshot, revision, cache):
    if snapshot.get("truncated") is not False:
        raise ValueError("A complete recursive tree is required")
    index = defaultdict(set)
    sources = 0
    for entry in snapshot["tree"]:
        if entry["type"] != "blob" or not entry["path"].endswith(SUFFIXES):
            continue
        sources += 1
        for block in blocks(read_source(entry["sha"], cache)):
            index[block].add(entry["path"])
    if not sources:
        raise ValueError("No source files in snapshot")
    matches = []
    listing = git("ls-tree", "-rz", "--full-tree", revision, "--", "shell/src")
    for record in listing.split(b"\0"):
        if not record:
            continue
        info, name = record.decode().split("\t", 1)
        mode, kind, oid = info.split()
        if mode == "120000" or kind != "blob" or not name.endswith(SUFFIXES):
            continue
        local = blocks(read_source(oid, None))
        counts = Counter(path for block in local for path in index.get(block, ()))
        if counts and max(counts.values()) >= 3:
            highest = max(counts.values())
            matches.append({"file": name, "shared": highest, "total": len(local),
                            "origins": sorted(path for path, count in counts.items() if count == highest)})
    matches.sort(key=lambda row: (-row["shared"], row["file"]))
    return {"revision": revision, "reference": snapshot["sha"], "sources": sources,
            "count": len(matches), "matches": matches}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tree", type=Path)
    parser.add_argument("--revision", default="HEAD")
    parser.add_argument("--cache", type=Path, help="Optional directory of upstream files named by Git blob ID")
    args = parser.parse_args()
    commit = git("rev-parse", "--verify", "--end-of-options", args.revision + "^{commit}").decode().strip()
    print(json.dumps(rank(json.loads(args.tree.read_text()), commit, args.cache), indent=2))
