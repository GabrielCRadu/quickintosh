"""A third scrolling Kitty must stay clipped during a slide to an empty workspace.
Run with HyprGlass, Hyprimate and quickintosh-terminal on private Hyprland.
"""
import io
import json
import os
from pathlib import Path
import subprocess as sp
import time

from PIL import Image, ImageChops


def ctl(*args):
    return sp.check_output(["hyprctl", *args], text=True, timeout=8).strip()


def lua(code):
    result = ctl("eval", code)
    assert result == "ok", result


def focus(desk):
    lua(f"hl.dispatch(hl.dsp.focus({{workspace={desk}}}))")


def capture(height):
    data = sp.check_output(["grim", "-g", f"0,0 1920x{height}", "-t", "ppm", "-"], timeout=8)
    return Image.open(io.BytesIO(data)).convert("RGB")


def client_row(frame, y):
    # The top strip and the body have the same solid blue client texture.
    red, _, blue = frame.crop((0, y, frame.width, y + 1)).split()
    return ImageChops.subtract(blue, red).point(lambda value: 255 if value > 120 else 0)


def exercise(out):
    monitor, = json.loads(ctl("-j", "monitors"))
    assert monitor["width"] == 1920 and monitor["scale"] == 1
    plugins = {p["name"] for p in json.loads(ctl("-j", "plugin", "list"))}
    assert {"hyprglass", "hyprimate", "quickintosh-terminal"} <= plugins
    lua('hl.config({general={layout="scrolling",gaps_out=10,gaps_in=5},decoration={rounding=20}})')
    config = (Path(__file__).resolve().parents[1] / "modules/hyprland-lua/hyprland.lua").read_text().splitlines()
    lua(next(line for line in config if line.startswith('hl.curve("emphasizedDecel"')))
    lua(next(line for line in config if line.startswith("hl.animation(") and '"workspaces"' in line))
    focus(2)
    time.sleep(.6)
    clients = []
    try:
        for _ in range(3):
            clients.append(sp.Popen(["kitty", "--config", "NONE", "-o", "background=#0055ee",
                                     "-o", "linux_display_server=wayland", "sh", "-c",
                                     "printf '\\033[?25l'; exec sleep 600"]))
            time.sleep(.45)
        for _ in range(100):
            if len(json.loads(ctl("-j", "clients"))) == 3:
                break
            time.sleep(.1)
        assert ctl("quickintosh:terminal", *"1 30 1 100 13 1 1 1 0".split()) == "ok 3 true 30"
        time.sleep(1)
        ctl("dismissnotify", "-1")
        windows = json.loads(ctl("-j", "clients"))
        assert len(windows) == 3 and all(w["workspace"]["id"] == 2 for w in windows)
        assert min(w["at"][0] for w in windows) < -800, "Expected a column off the left edge"
        y, = {w["at"][1] for w in windows}
        count = int(os.environ.get("QI_SWITCH_COUNT", "100"))
        frames = moving = flashes = 0
        started = time.monotonic()
        for i in range(count):
            focus(1 + i % 2)
            # Interrupt some slides and allow others to finish.
            deadline = time.monotonic() + (.12 if i % 10 in (4, 5, 6, 7) else .48)
            while time.monotonic() < deadline:
                frame = capture(y + 72)
                strip = client_row(frame, y + 8)
                body = client_row(frame, y + 52)
                frames += 1
                visible = body.histogram()[255]
                if 100 < visible < 1700:
                    moving += 1
                mismatch = ImageChops.difference(strip, body).histogram()[255]
                if mismatch > 8:
                    if not flashes:
                        frame.save(out / "detached-strip.png")
                    flashes += 1
        print(dict(switches=count, frames=frames, moving=moving, flashes=flashes,
                   seconds=round(time.monotonic() - started, 2)), flush=True)
        assert moving >= count and not flashes
    finally:
        for client in clients:
            client.terminate()
            client.wait(timeout=5)


if __name__ == "__main__":
    assert Path(os.environ["XDG_RUNTIME_DIR"]).resolve().is_relative_to("/tmp")
    assert Path.home().resolve().is_relative_to("/tmp")
    assert os.environ["QUICKINTOSH_TEST_PRIVATE_HYPRLAND"] == os.environ["HYPRLAND_INSTANCE_SIGNATURE"]
    assert os.environ["QUICKINTOSH_TEST_PRIVATE_WAYLAND"] == os.environ["WAYLAND_DISPLAY"]
    exercise(Path(os.environ["QUICKINTOSH_REVIEW_DIR"]))
