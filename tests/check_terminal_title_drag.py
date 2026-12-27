"""The title bar of a dragged Kitty keeps its colour, in a private Hyprland.

A translucent Kitty with the desktop's shadow, hyprglass, hyprimate and the quickintosh-terminal
decoration rests, then is dragged by its title over a plain backdrop. While it moves,
Hyprland draws it into a picture of its own, where the window's shadow lies under the title
too: the title must not darken over it (#29).
"""
import json
import os
from pathlib import Path
import subprocess
import time

from PIL import Image

assert all(Path(os.environ[k]).resolve().is_relative_to("/tmp") for k in ("HOME", "XDG_RUNTIME_DIR"))
OUT = Path(os.environ["QUICKINTOSH_REVIEW_DIR"])
OUT.mkdir(parents=True, exist_ok=True)
CONFIG = """hl.config({decoration={rounding=12,shadow={enabled=true,range=40,render_power=4,color="rgba(00000080)"},
blur={enabled=true,size=16,passes=5}},misc={background_color="rgb(7090a0)"}})
hl.window_rule({match={class="^kitty$"},float=true,opacity="0.99 0.98"})"""


def ctl(*args):
    return subprocess.run(["hyprctl", *args], capture_output=True, text=True, timeout=8, check=True).stdout.strip()


def window():
    return next((c for c in json.loads(ctl("-j", "clients")) if c["class"] == "kitty" and c["mapped"]), None)


def settled(check, label):
    until, before = time.monotonic() + 15, None
    while time.monotonic() < until:
        now = check()
        if now and now == before:
            return now
        before = now
        time.sleep(.3)
    raise AssertionError(label)


def shades(name):
    """Mean colour of the empty right half of the title and of the body below it."""
    path = OUT / f"{name}.png"
    subprocess.run(["grim", str(path)], check=True, timeout=10)
    image = Image.open(path).convert("RGB")
    (x, y), (w, _) = window()["at"], window()["size"]
    result = []
    for top, bottom in ((y - 20, y - 8), (y + 60, y + 72)):
        area = list(image.crop((x + w // 2, top, x + w - 60, bottom)).getdata())
        result.append([sum(p[i] for p in area) / len(area) for i in range(3)])
    return result


def main():
    assert ctl("eval", CONFIG) == "ok"
    kitty = subprocess.Popen(["kitty", "--config", "NONE", "-o", "background=#101418", "-o", "background_opacity=0.35",
                              "-o", "linux_display_server=wayland", "sh", "-c", "printf '\\033[?25l'; exec sleep 600"])
    pointer = subprocess.Popen([os.environ["QUICKINTOSH_TEST_PRIVATE_POINTER"]], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)

    def point(line):
        pointer.stdin.write(line + "\n")
        pointer.stdin.flush()
        assert pointer.stdout.readline() == "ok\n", line

    try:
        settled(window, "Kitty did not open")
        ctl("quickintosh:terminal", *"1 30 2 20 13 1 1 1 0".split())
        ctl("dismissnotify", "-1")
        at = f'window="address:{window()["address"]}"'
        for step in ("resize({x=900,y=500,%s})", "move({x=300,y=250,%s})"):
            assert ctl("eval", f"hl.dispatch(hl.dsp.window.{step % at})") == "ok"
        settled(lambda: (window()["at"], window()["size"]), "Kitty did not settle")
        time.sleep(1)
        seen = {"rest": shades("rest")}
        point("at 900 235")
        point("down")
        for n in range(1, 40):
            point(f"at {900 + n * 6} {235 + n * 4}")
            time.sleep(.016)
            if n in (10, 25, 39):
                seen[f"drag-{n}"] = shades(f"drag-{n}")
        time.sleep(.6)
        seen["held"] = shades("held")
        point("up")
        time.sleep(1)
        seen["after"] = shades("after")
        print(json.dumps(seen))
        for name, (title, body) in seen.items():
            assert max(abs(a - b) for a, b in zip(title, seen["rest"][0])) <= 8, (name, title, seen["rest"][0])
        print("PASS the title keeps its colour while dragged")
    finally:
        kitty.terminate()
        pointer.terminate()


if __name__ == "__main__":
    main()
