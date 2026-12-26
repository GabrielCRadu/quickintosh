"""Limit changes in PlayerWidgetReview to the idle music PNG and its shadow."""
import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageChops

STEPS = ["idle-0", "seek-0"] + [f"{state}-{step}" for state in ("play", "captions", "return")
                                for step in range(0, 101, 25)]
FRAMES = {f"{scale}/{theme}-{step}.png" for scale in (100, 125, 150, 200)
          for theme in ("light", "dark") for step in STEPS}


def verified(folder):
    manifest = json.loads((folder / "manifest.json").read_text())
    if manifest.keys() != FRAMES:
        raise ValueError(f"Unexpected frame list in {folder}")
    for name, digest in manifest.items():
        if hashlib.sha256((folder / name).read_bytes()).hexdigest() != digest:
            raise ValueError(f"Modified capture {folder / name}")


def check(reference, candidate):
    verified(reference)
    verified(candidate)
    offsets = []
    unexpected = []
    changed = 0
    for name in sorted(FRAMES):
        scale = int(name.split("/")[0]) / 100
        with Image.open(reference / name) as before, Image.open(candidate / name) as after:
            if before.size != (round(700 * scale), round(692 * scale)) or after.size != before.size:
                raise ValueError(f"Wrong size in {name}")
            diff = ImageChops.difference(before.convert("RGBA"), after.convert("RGBA"))
            changed += diff.getbbox(alpha_only=False) is not None
            if name.endswith("-idle-0.png"):
                for x, y, side in ((35, 35, 92), (255, 35, 60), (121, 255, 228)):
                    bounds = tuple(round((pos + side * ratio) * scale)
                                   for pos, ratio in ((x, .17), (y, .15), (x, .8), (y, .84)))
                    edges = []
                    for image in (before, after):
                        ink = image.crop(bounds).convert("L").point(lambda value: 255 if value > 120 else 0)
                        if not ink.getbbox():
                            raise ValueError(f"Missing note in {name} at {bounds}")
                        edges.append(ink.getbbox())
                    offsets.append(max(abs(a - b) for a, b in zip(*edges)) / scale)
                    diff.paste((0, 0, 0, 0), bounds)
            if diff.getbbox(alpha_only=False):
                unexpected.append((name, diff.getbbox(alpha_only=False), diff.getextrema()))
    print(f"{changed}/{len(FRAMES)} changed, {len(offsets)} notes, max edge shift {max(offsets)} logical px")
    if max(offsets) > 2:
        raise ValueError("Check note dimensions and placement")
    if unexpected:
        print(f"{len(unexpected)} frames differ outside idle notes")
        for name, box, extrema in unexpected:
            print(name, box, "max channel difference", max(high for low, high in extrema))
        raise ValueError("Differences outside idle notes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path)
    parser.add_argument("candidate", type=Path)
    args = parser.parse_args()
    check(args.reference, args.candidate)
