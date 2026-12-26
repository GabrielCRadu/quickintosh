"""Rank source pairs for manual review. Read pinned Git blobs without network access."""
import argparse
from collections import Counter, defaultdict
from difflib import SequenceMatcher
import json
from pathlib import Path
import re
import subprocess

from source_inventory import ROOT

SUFFIXES = (".qml", ".js", ".py", ".frag", ".lua")
EXTRA_SUFFIXES = (".sh", ".vert", ".conf", ".in")
PROJECTS = re.compile(r"lickintosh|quickintosh|liquintosh|macshell|maclock", re.I)


def normalized(text):
    return [(number, re.sub(r"\s+", "", line))
            for number, line in enumerate(PROJECTS.sub("project", text).splitlines(), 1)
            if len(line.strip()) > 14 and not line.strip().startswith(("//", "import ", "#"))]


def triples(rows):
    lines = [line for _, line in rows]
    return set(zip(lines, lines[1:], lines[2:]))


def blocks(text):
    return triples(normalized(text))


def longest_run(local, origin):
    """Report original file positions even when imports and comments were skipped."""
    match = SequenceMatcher(None, [v for _, v in local], [v for _, v in origin],
                            autojunk=False).find_longest_match()
    if not match.size:
        return None
    return {"lines": match.size,
            "local": [local[match.a][0], local[match.a + match.size - 1][0]],
            "origin": [origin[match.b][0], origin[match.b + match.size - 1][0]]}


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


def rank(snapshot, revision, cache, *, repository=False):
    if snapshot.get("truncated") is not False:
        raise ValueError("A complete recursive tree is required")
    index = defaultdict(set)
    originals = {}
    suffixes = SUFFIXES + EXTRA_SUFFIXES if repository else SUFFIXES
    for entry in snapshot["tree"]:
        if entry["type"] != "blob" or entry.get("mode") == "120000" or not entry["path"].endswith(suffixes):
            continue
        rows = normalized(read_source(entry["sha"], cache))
        originals[entry["path"]] = rows
        for block in triples(rows):
            index[block].add(entry["path"])
    if not originals:
        raise ValueError("No source files in snapshot")
    matches = []
    listing = git("ls-tree", "-rz", "--full-tree", revision, "--", *([] if repository else ["shell/src"]))
    for record in listing.split(b"\0"):
        if not record:
            continue
        info, name = record.decode().split("\t", 1)
        mode, kind, oid = info.split()
        if mode == "120000" or kind != "blob" or not name.endswith(suffixes):
            continue
        rows = normalized(read_source(oid, None))
        local = triples(rows)
        counts = Counter(path for block in local for path in index.get(block, ()))
        if counts and max(counts.values()) >= 3:
            highest = max(counts.values())
            origins = sorted(path for path, count in counts.items() if count == highest)
            matches.append({"file": name, "shared": highest, "total": len(local), "origins": origins,
                            "longest": {path: longest_run(rows, originals[path]) for path in origins}})
    matches.sort(key=lambda row: (-row["shared"], row["file"]))
    return {"revision": revision, "reference": snapshot["sha"], "sources": len(originals),
            "count": len(matches), "matches": matches}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("tree", type=Path)
    parser.add_argument("--revision", default="HEAD")
    parser.add_argument("--cache", type=Path, help="Optional directory of upstream files named by Git blob ID")
    parser.add_argument("--repository", action="store_true",
                        help="Scan the whole repository and include .sh, .vert, .conf and .in files")
    args = parser.parse_args()
    commit = git("rev-parse", "--verify", "--end-of-options", args.revision + "^{commit}").decode().strip()
    print(json.dumps(rank(json.loads(args.tree.read_text()), commit, args.cache, repository=args.repository), indent=2))
