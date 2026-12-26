"""Check the scope of bitmap changes against a sealed review_clocks capture."""
import argparse
import hashlib
import json
from pathlib import Path

from PIL import Image, ImageChops


def regions(scene):
    if scene == "header":
        for x in (189, 240, 291):
            yield x - 13, 480, x + 13, 516
    elif scene == "symbols":
        for x, y, w, h in ((170, 108, 80, 13), (186, 226, 90, 15), (242, 357, 117, 21)):
            yield x - w, y - h, x + w, y + h
    else:
        for row, unit in enumerate((.85, 1, 1.25, 1.5, 2)):
            y = 43 + 100 * row + 13 * unit
            for sign in (-1, 0, 1):
                x = 240 + sign * (40 + 24 * unit)
                radius = 12 * unit + 2 if sign else 18 * unit + 12
                yield x - radius, y - radius, x + radius, y + radius


def measure(image):
    # The settled controls are white on a uniform background.
    gray = image.convert("L")
    signal = ImageChops.difference(gray, Image.new("L", gray.size, gray.getpixel((0, 0))))
    total = moment_x = moment_y = 0
    for index, weight in enumerate(signal.tobytes()):
        row, column = divmod(index, signal.width)
        total += weight
        moment_x += column * weight
        moment_y += row * weight
    if not total:
        raise ValueError("Empty control")
    return total, moment_x / total, moment_y / total


def check(scene, reference, candidate):
    expected = json.loads((reference / "manifest.json").read_text())
    actual = json.loads((candidate / "manifest.json").read_text())
    counts = {"transport": 120, "symbols": 40, "header": 160}
    if len(expected) != counts[scene] or expected.keys() != actual.keys():
        raise ValueError("Missing or unexpected captures")
    errors, shifts, changes = [], [], []
    for name in expected:
        scale = int(name.split("/")[0]) / 100
        for folder, manifest in ((reference, expected), (candidate, actual)):
            if hashlib.sha256((folder / name).read_bytes()).hexdigest() != manifest[name]:
                raise ValueError(f"Modified frame {folder / name}")
        with Image.open(reference / name) as before, Image.open(candidate / name) as after:
            if before.size != (round(480 * scale), round(560 * scale)) or before.size != after.size:
                raise ValueError(f"Unexpected dimensions in {name}")
            delta = ImageChops.difference(before.convert("RGBA"), after.convert("RGBA"))
            changes.append(delta.getbbox(alpha_only=False) is not None)
            for index, bounds in enumerate(regions(scene)):
                box = tuple(round(v * scale) for v in bounds)
                delta.paste((0, 0, 0, 0), box)
                if scene == "transport" and name.endswith(("-pause-0.png", "-pause-100.png")):
                    # Use a tight crop to avoid including an adjacent button.
                    x = (bounds[0] + bounds[2]) / 2
                    y = (bounds[1] + bounds[3]) / 2
                    radius = (12, 14, 17, 20, 25)[index // 3]
                    crop = tuple(round(v * scale) for v in (x-radius, y-radius, x+radius, y+radius))
                    a, ax, ay = measure(before.crop(crop))
                    b, bx, by = measure(after.crop(crop))
                    errors.append(abs(b / a - 1))
                    shifts.append(max(abs(bx - ax), abs(by - ay)) / scale)
            if delta.getbbox(alpha_only=False):
                raise ValueError(f"Changes outside controls in {name}: {delta.getbbox(alpha_only=False)}")
    print(scene, sum(changes), "changed frames of", len(expected))
    if shifts:
        print(len(shifts), "controls, maximum logical shift", max(shifts), "maximum relative ink change", max(errors))
        if max(shifts) > 1 or max(errors) > .10:
            raise ValueError("Check alignment and weight of settled controls")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("scene", choices=("transport", "symbols", "header"))
    parser.add_argument("reference", type=Path)
    parser.add_argument("candidate", type=Path)
    args = parser.parse_args()
    check(args.scene, args.reference, args.candidate)
