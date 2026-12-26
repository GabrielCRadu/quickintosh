"""Verify that changing the seven player icons leaves the rest of the widget intact."""
import argparse
from pathlib import Path

from PIL import Image, ImageChops

from check_player_art import FRAMES, verified


def controls():
    # Centre, width and height of the clickable areas in PlayerWidgetReview.
    yield 168, 58, 46, 46
    for left, top, height in ((232, 12, 202), (12, 232, 446)):
        yield left + 404, top + (37 if height == 202 else 33), 38, 38
        for x, width in ((47, 44), (133.8, 56), (223, 56), (312.2, 56), (399, 44)):
            yield left + x, top + height - 44, width, 52 if x == 223 else 44


def check(reference, candidate):
    verified(reference)
    verified(candidate)
    residual = []
    for name in sorted(FRAMES):
        scale = int(name.split("/")[0]) / 100
        with Image.open(reference / name) as before, Image.open(candidate / name) as after:
            if before.size != (round(700 * scale), round(692 * scale)) or after.size != before.size:
                raise ValueError(f"Unexpected dimensions in {name}")
            delta = ImageChops.difference(before.convert("RGBA"), after.convert("RGBA"))
            for x, y, w, h in controls():
                bounds = tuple(round(v * scale) for v in (x - w/2, y - h/2, x + w/2, y + h/2))
                if name.endswith("-seek-0.png"):
                    lo, hi = after.crop(bounds).convert("L").getextrema()
                    if hi - lo < 30:
                        raise ValueError(f"Missing control in {name} at {bounds}")
                delta.paste((0, 0, 0, 0), bounds)
            box = delta.getbbox(alpha_only=False)
            if box:
                residual.append((name, box, max(high for low, high in delta.getextrema())))
    print(f"{len(residual)}/{len(FRAMES)} frames differ outside the 13 buttons")
    if residual:
        for name, box, peak in residual:
            print(name, box, "max channel difference", peak)
        raise ValueError("Changes outside player buttons")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("reference", type=Path)
    parser.add_argument("candidate", type=Path)
    args = parser.parse_args()
    check(args.reference, args.candidate)
