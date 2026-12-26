"""Check every pixel outside forecast icon slots and measure the silhouettes."""
import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageChops


def slots(scene, name):
    if scene == "symbols":
        for row in range(9):
            for column, size in enumerate((15.3, 18, 20, 27, 36, 40)):
                yield 40 + 80 * column, 40 + 60 * row, size / 2 + 2
        return
    if name.endswith("-empty.png"):
        return
    yield 96, 477, 12
    for i in range(4):
        yield 262 + 38.75 * i, 465, 11
    if name.endswith("-compact.png"):
        yield 186, 101, 12
        return
    yield 394, 58, 12
    for i in range(6):
        yield 76 + 328 * (i + .5) / 6, 184, 11
    for i in range(5):
        yield 157, 235.5 + i * 27, 11


def bounds(tile):
    background = Image.new("RGB", tile.size, tile.getpixel((0, 0)))
    contrast = ImageChops.difference(tile, background)
    red, green, blue = contrast.split()
    signal = ImageChops.lighter(red, ImageChops.lighter(green, blue))
    box = signal.point(lambda value: 255 if value >= 40 else 0).getbbox()
    if not box:
        raise ValueError("Missing weather symbol")
    return box


def check(scene, reference, candidate):
    expected, actual = [json.loads((folder / "manifest.json").read_text()) for folder in (reference, candidate)]
    if len(expected) != (40 if scene == "symbols" else 80) or expected.keys() != actual.keys():
        raise ValueError("Missing or unexpected captures")
    shifts, ratios = [], []
    changed = 0
    for name in expected:
        scale = int(name.split("/")[0]) / 100
        for folder, manifest in ((reference, expected), (candidate, actual)):
            if hashlib.sha256((folder / name).read_bytes()).hexdigest() != manifest[name]:
                raise ValueError(f"Modified frame {folder / name}")
        with Image.open(reference / name) as before, Image.open(candidate / name) as after:
            if before.size != (round(480 * scale), round(560 * scale)) or before.size != after.size:
                raise ValueError(f"Unexpected dimensions in {name}")
            delta = ImageChops.difference(before.convert("RGBA"), after.convert("RGBA"))
            changed += int(delta.getbbox(alpha_only=False) is not None)
            for x, y, radius in slots(scene, name):
                box = tuple(round(v * scale) for v in (x-radius, y-radius, x+radius, y+radius))
                if scene == "symbols" and name.endswith("-0.png"):
                    a, b = (bounds(frame.crop(box).convert("RGB")) for frame in (before, after))
                    for axis in (0, 1):
                        shifts.append(abs(a[axis] + a[axis+2] - b[axis] - b[axis+2]) / (2 * scale))
                        ratios.append((b[axis+2] - b[axis]) / (a[axis+2] - a[axis]))
                delta.paste((0, 0, 0, 0), box)
            if delta.getbbox(alpha_only=False):
                raise ValueError(f"Unexpected change {name}: {delta.getbbox(alpha_only=False)}")
    print(scene, changed, "changed frames of", len(expected))
    if shifts:
        print(len(shifts)//2, "symbols, maximum center shift", max(shifts), "size ratios", min(ratios), max(ratios))
        if max(shifts) > 2 or min(ratios) < .70 or max(ratios) > 1.30:
            raise ValueError("Review forecast symbol sizes and alignment")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scene", choices=("weather", "symbols"))
    parser.add_argument("reference", type=Path)
    parser.add_argument("candidate", type=Path)
    args = parser.parse_args()
    check(args.scene, args.reference, args.candidate)
