"""Check the three small widget symbols and the moving lock-screen lyrics button."""
import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageChops


def slots(scene, name):
    if scene == "symbols":
        for x, y, size in ((170, 171, 12.75), (186, 296, 15), (240, 449, 22.5)):
            for offset in (-1, 0, 1):
                yield x + offset * (size + 12), y, size / 2 + 2
        return
    # At 840 x 560 the card moves 221 logical px to make space for the text.
    _, mode, step = name.removesuffix(".png").split("-")
    t = (0, 163, 325, 488, 650)[int(step) // 25] / 650
    remaining = (1 - t) ** 5
    side = {"open": 0, "advance": 0, "side": 1 - remaining, "plain": remaining}[mode]
    yield 551 - 221 * side, 502 - 8 * side, 10


def check(scene, reference, candidate):
    modes = [""] if scene == "symbols" else ["open-", "advance-", "side-", "plain-"]
    names = {f"{scale}/{theme}-{mode}{t}.png" for scale in (100, 125, 150, 200)
             for theme in ("dark", "light") for mode in modes for t in range(0, 101, 25)}
    for folder in (reference, candidate):
        hashes = json.loads((folder / "manifest.json").read_text())
        if hashes.keys() != names:
            raise ValueError(f"Incomplete scene in {folder}")
        for name, digest in hashes.items():
            if hashlib.sha256((folder / name).read_bytes()).hexdigest() != digest:
                raise ValueError(f"Changed file in {folder}: {name}")

    outside = []
    for name in sorted(names):
        scale = int(name.split("/")[0]) / 100
        width = 480 if scene == "symbols" else 840
        with Image.open(reference / name) as before, Image.open(candidate / name) as after:
            if before.size != (round(width * scale), round(560 * scale)) or before.size != after.size:
                raise ValueError(f"Wrong dimensions in {name}")
            diff = ImageChops.difference(before.convert("RGBA"), after.convert("RGBA"))
            for x, y, r in slots(scene, name.split("/")[1]):
                box = tuple(round(v * scale) for v in (x-r, y-r, x+r, y+r))
                if scene == "symbols":
                    extrema = after.crop(box).convert("RGB").getextrema()
                    if max(high - low for low, high in extrema) < 25:
                        raise ValueError(f"Missing icon in {name} at {box}")
                diff.paste((0, 0, 0, 0), box)
            if diff.getbbox(alpha_only=False):
                outside.append((name, diff.getbbox(alpha_only=False), max(hi for lo, hi in diff.getextrema())))
    print(f"{len(outside)}/{len(names)} frames differ outside {scene} icons")
    if outside:
        for row in outside:
            print(*row)
        raise ValueError("Differences outside icon slots")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scene", choices=("symbols", "caption"))
    parser.add_argument("reference", type=Path)
    parser.add_argument("candidate", type=Path)
    args = parser.parse_args()
    check(args.scene, args.reference, args.candidate)
