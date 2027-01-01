"""Stage Manager with the real desktop configuration, in a private Hyprland.

Windows keep their place and size when their stage comes back, in every window mode and
on every monitor, and the strip gives way to a window that covers it. Uses the shell of
the bundle and the Lua files of this checkout. Names after the script choose the checks.
"""
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import time
import traceback

from PIL import Image

HOME = Path(os.environ['HOME'])
OUT = Path(os.environ['QUICKINTOSH_REVIEW_DIR'])
SOURCE = Path(os.environ['QUICKINTOSH_TEST_SOURCE'])
QS = os.environ['QUICKINTOSH_TEST_QS']
LUA = Path(__file__).resolve().parents[1] / 'modules/hyprland-lua'
assert HOME.resolve().is_relative_to('/tmp') and Path(os.environ['XDG_RUNTIME_DIR']).resolve().is_relative_to('/tmp')
OUT.mkdir(parents=True, exist_ok=True)
APP = HOME / 'app'
WALLPAPER = (18, 52, 64)
COLORS = {'browser': '8e44ad', 'editor': '27ae60', 'files': 'c0392b', 'notes': 'f39c12'}
SHELL = '''import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.workspaceoverview
import "workspaceoverview/StageModel.js" as Model
ShellRoot {
 Variants { model: Quickshell.screens
  PanelWindow { required property var modelData; screen: modelData
   anchors { top: true; bottom: true; left: true; right: true }
   WlrLayershell.layer: WlrLayer.Background; exclusionMode: ExclusionMode.Ignore; color: "#123440" } }
 Variants { model: Quickshell.screens
  PanelWindow { required property var modelData; screen: modelData
   anchors { top: true; left: true; right: true } color: "#0c2028"; implicitHeight: 32; exclusiveZone: 32 } }
 StageManager {}
 IpcHandler { target: 'qa'
  function ready(): bool { return SettingsPreferences.ready }
  function recents(value: bool): void { SettingsPreferences.stageManager.recents = value }
  function still(value: bool): void { SettingsPreferences.accessibility.reduceMotion = value }
  function select(address: string): bool { return StageManagerState.selectAddress(address) }
  function join(space: int, address: string): void {
   StageManagerState.activate(space, StageManagerState.groups(space).find(r => r.windows.some(w => w.address === address)), true)
  }
 }
}
'''


def ctl(*args):
    return subprocess.run(['hyprctl', *args], capture_output=True, text=True, timeout=8, check=True).stdout.strip()


def lua(script):
    result = subprocess.run(['hyprctl', 'eval', script], capture_output=True, text=True, timeout=8).stdout.strip()
    assert result == 'ok', (script, result)


def dispatch(expression):
    lua(f'hl.dispatch(hl.dsp.{expression})')


def eventually(check, label, timeout=10):
    until = time.monotonic() + timeout
    while time.monotonic() < until:
        if value := check():
            return value
        time.sleep(.05)
    raise AssertionError(label)


def clients():
    return {c['class']: c for c in json.loads(ctl('-j', 'clients')) if c['mapped']}


def frame(name):
    """What the user sees of a window's place: position, size, floating and maximized."""
    c = clients()[name]
    return c['at'] + c['size'] + [c['floating'], c['fullscreen']]


def address(name):
    return clients()[name]['address']


def target(name):
    return f'window="address:{address(name)}"'


def parked(name):
    return clients()[name]['workspace']['name'].startswith('special:qistage_')


def ipc(*args):
    return subprocess.run([QS, '-p', str(APP), 'ipc', 'call', *args], capture_output=True, text=True, timeout=8).stdout.strip()


class Pointer:
    def __init__(self):
        self.process = subprocess.Popen([os.environ['QUICKINTOSH_TEST_PRIVATE_POINTER']], stdin=subprocess.PIPE,
                                        stdout=subprocess.PIPE, text=True)

    def __call__(self, *lines):
        for line in lines:
            self.process.stdin.write(line + '\n')
            self.process.stdin.flush()
            assert self.process.stdout.readline() == 'ok\n', line
            time.sleep(.03)


class Desktop:
    def __init__(self):
        self.apps, self.shell, self.pointer = {}, None, Pointer()

    def open(self, *names):
        for name in names:
            color = COLORS[name]
            self.apps[name] = subprocess.Popen(
                ['foot', '-a', name, '-T', name, '-o', 'csd.preferred=none', '-o', f'colors.background={color}',
                 '-o', f'colors-dark.background={color}', '-o', 'resize-by-cells=no', 'sleep', '900'],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            eventually(lambda: name in clients(), name + ' opens')
            time.sleep(.3)

    def start(self):
        with (OUT / 'shell.log').open('a') as log:
            self.shell = subprocess.Popen([QS, '-p', str(APP)], stdout=log, stderr=log)
        eventually(lambda: ipc('qa', 'ready') == 'true', 'shell', 30)

    def stage(self, on):
        ipc('stageManager', 'enable' if on else 'disable')
        eventually(lambda: ipc('stageManager', 'status') == ('enabled' if on else 'disabled'), 'switch')
        time.sleep(.9)

    def mode(self, name):
        lua(f"hl._quickintoshWM.select('{name}')")
        time.sleep(.3)

    def place(self, name, x, y, width, height):
        dispatch(f'window.resize({{x={width},y={height},{target(name)}}})')
        dispatch(f'window.move({{x={x},y={y},{target(name)}}})')
        time.sleep(.25)
        assert frame(name)[:4] == [x, y, width, height], (name, frame(name))

    def select(self, name):
        """As the Dock and the switcher do it."""
        assert ipc('qa', 'select', address(name)) == 'true', (name, 'was not parked')
        eventually(lambda: not parked(name), name + ' returns')
        time.sleep(.7)

    def shot(self, name):
        subprocess.run(['grim', str(OUT / (name + '.png'))], check=True, timeout=10, stderr=subprocess.DEVNULL)
        return Image.open(OUT / (name + '.png')).convert('RGB')

    def reset(self):
        """Every check starts with Stage Manager off, no windows and no memory of the last one."""
        if self.shell and self.shell.poll() is None:
            ipc('qa', 'recents', 'true')
            self.stage(False)
        for process in self.apps.values():
            process.kill()
            process.wait()
        self.apps = {}
        eventually(lambda: not clients(), 'windows close')
        self.pointer('at 1500 900')
        dispatch('focus({workspace=1})')
        self.mode('macos')


def configure():
    """The installed configuration with this checkout's Lua files, except for the programs it starts."""
    folder = HOME / '.config/hypr'
    shutil.copytree(Path(os.environ['QUICKINTOSH_TEST_BUNDLE']) / 'hypr', folder)
    for path in (folder, *folder.iterdir()):
        path.chmod(0o755)
    built = (folder / 'hyprland.lua').read_text()
    canvas = re.search(r'^local hyprCanvasPlugin = "(.*)"$', built, re.M)[1]
    for path in LUA.glob('*.lua'):
        if path.name != 'cursor-locate.lua':
            (folder / path.name).write_text(path.read_text().replace('@HYPR_CANVAS_PLUGIN@', canvas))
    for name in ('nixos-rice', 'infinite-desktop'):
        (HOME / '.local/state' / name).mkdir(parents=True, exist_ok=True)
    (HOME / '.local/state/nixos-rice/active-shell').write_text('quickintosh')
    rice = HOME / 'rice'
    rice.write_text('#!/bin/sh\n[ "$1" = capabilities ] && echo \'return {["switcher-next"]=true}\'\nexit 0\n')
    rice.chmod(0o755)
    text = (folder / 'hyprland.lua').read_text().replace('/home/pg', str(HOME)).replace('require("noctalia").apply_theme()', '')
    text, found = re.subn(r'(?m)^local rice *=.*$', f'local rice = "{rice}"', text)
    assert found == 1
    script = HOME / 'desktop.lua'
    script.write_text('local hl=setmetatable({exec_cmd=function() end},{__index=hl,__newindex=hl})\n' + text)
    config = Path(os.environ['QUICKINTOSH_TEST_CONFIG'])
    config.write_text(config.read_text() + f"""
dofile('{script}')
hl.config({{animations={{enabled=false}}}})
hl.monitor({{output="",mode="1920x1080@60",position="0x0",scale=1}})
""")
    assert ctl('reload') == 'ok'
    eventually(lambda: ctl('eval', 'assert(hl._quickintoshWM)') == 'ok', 'configuration')
    assert not ctl('configerrors'), ctl('configerrors')
    ctl('dismissnotify')
    APP.mkdir()
    for item in SOURCE.iterdir():
        if item.name != 'shell.qml':
            (APP / item.name).symlink_to(item)
    (APP / 'shell.qml').write_text(SHELL)
    (HOME / '.config/quickintosh/core').mkdir(parents=True, exist_ok=True)
    (HOME / '.config/quickintosh/core/settings-preferences.json').write_text('{}')


def returns(d, name, others, times=1):
    """Leave a window for each of the others and come back; nothing may have moved."""
    frames = {name: frame(name)}
    for other in others:  # A parked tile has no place on the desk yet.
        d.select(other)
        frames[other] = frame(other)
    d.select(name)
    for _ in range(times):
        for other in others:
            d.select(other)
            assert parked(name), (name, 'stayed on the desk')
            assert frame(other) == frames[other], (other, frames[other], frame(other))
            d.select(name)
            assert frame(name) == frames[name], (name, frames[name], frame(name))


def floating(d):
    """The report: move and resize a window, go to another application, come back."""
    d.open('files', 'editor', 'browser')
    d.stage(True)
    assert not parked('browser') and parked('editor') and parked('files'), clients()
    d.place('browser', 300, 110, 1240, 860)
    d.shot('floating-before')
    d.pointer(f'at 70 {540}')
    time.sleep(.3)
    d.pointer('down', 'up')  # The card in the middle of the strip.
    eventually(lambda: parked('browser'), 'another stage')
    time.sleep(.7)
    d.pointer('at 1700 900')
    d.select('browser')
    d.shot('floating-after')
    assert frame('browser') == [300, 110, 1240, 860, True, 0], frame('browser')
    d.select('editor')
    d.place('editor', 420, 260, 900, 500)
    d.select('browser')
    returns(d, 'browser', ['editor', 'files'], 3)


def together(d):
    """Several windows in one group."""
    d.open('files', 'editor', 'browser')
    d.stage(True)
    ipc('qa', 'join', '1', address('editor'))
    eventually(lambda: not parked('editor') and not parked('browser'), 'group')
    time.sleep(.6)
    d.place('browser', 260, 90, 900, 700)
    d.place('editor', 900, 400, 840, 560)
    frames = frame('browser'), frame('editor')
    for _ in range(3):
        d.select('files')
        assert parked('browser') and parked('editor')
        d.select('editor')
        assert not parked('browser')
        assert (frame('browser'), frame('editor')) == frames, (frames, frame('browser'), frame('editor'))


def tiled(d):
    """Tiles fill the desk again, and a tile grouped with another keeps its side."""
    d.mode('tiled')
    d.open('files', 'editor', 'browser')
    d.stage(True)
    assert not frame('browser')[4]
    returns(d, 'browser', ['editor', 'files'], 2)
    ipc('qa', 'join', '1', address('editor'))
    eventually(lambda: not parked('editor'), 'group')
    time.sleep(.6)
    frames = frame('browser'), frame('editor')
    d.select('files')
    d.select('browser')
    assert (frame('browser'), frame('editor')) == frames, (frames, frame('browser'), frame('editor'))


def floating_among_tiles(d):
    """A window the user floated in the tiled mode."""
    d.mode('tiled')
    d.open('files', 'editor', 'browser')
    dispatch(f'window.float({{action="enable",{target("browser")}}})')
    d.stage(True)
    d.place('browser', 330, 170, 1000, 640)
    returns(d, 'browser', ['editor', 'files'], 2)


def canvas(d):
    """The canvas floats its windows by its own rule."""
    d.mode('canvas')
    d.open('files', 'editor', 'browser')
    d.stage(True)
    d.place('browser', 330, 170, 1000, 640)
    returns(d, 'browser', ['editor', 'files'], 2)


def maximized(d):
    """Maximized windows come back maximized, and still know where they were before."""
    d.open('files', 'editor', 'browser')
    d.stage(True)
    d.place('browser', 300, 110, 1240, 860)
    lua(f'hl._quickintoshWM.zoom("{address("browser")}",false)')
    time.sleep(.5)
    big = frame('browser')
    assert big[5] == 1, big
    d.select('editor')
    d.place('editor', 420, 260, 900, 500)
    d.select('browser')
    assert frame('browser') == big, (big, frame('browser'))
    d.select('editor')
    lua(f'hl._quickintoshWM.zoom("{address("editor")}",false)')
    time.sleep(.5)
    both = frame('editor')
    for _ in range(2):  # Both are maximized, and a third stage parks them in the same place.
        d.select('files')
        d.select('browser')
        assert frame('browser') == big, ('with two', big, frame('browser'))
        d.select('files')
        d.select('editor')
        assert frame('editor') == both, ('with two', both, frame('editor'))
    lua(f'hl._quickintoshWM.zoom("{address("editor")}",false)')
    time.sleep(.5)
    assert frame('editor') == [420, 260, 900, 500, True, 0], ('restored', frame('editor'))
    d.select('browser')
    lua(f'hl._quickintoshWM.zoom("{address("browser")}",false)')
    time.sleep(.5)
    assert frame('browser') == [300, 110, 1240, 860, True, 0], ('restored', frame('browser'))


def fullscreen(d):
    d.open('files', 'browser')
    d.stage(True)
    d.place('browser', 300, 110, 1240, 860)
    dispatch(f'window.fullscreen({{mode="fullscreen",action="set",{target("browser")}}})')
    time.sleep(.4)
    full = frame('browser')
    assert full[5] == 2, full
    d.select('files')
    d.select('browser')
    assert frame('browser') == full, (full, frame('browser'))
    dispatch(f'window.fullscreen({{mode="fullscreen",action="unset",{target("browser")}}})')
    time.sleep(.4)
    assert frame('browser') == [300, 110, 1240, 860, True, 0], frame('browser')


def closed(d):
    """A window that closes while it is parked leaves the others alone."""
    d.open('files', 'editor', 'browser')
    d.stage(True)
    d.place('browser', 300, 110, 1240, 860)
    d.select('editor')
    d.place('editor', 420, 260, 900, 500)
    d.apps.pop('files').kill()
    eventually(lambda: 'files' not in clients(), 'closed')
    time.sleep(.5)
    d.select('browser')
    assert frame('browser') == [300, 110, 1240, 860, True, 0], frame('browser')
    d.apps.pop('browser').kill()
    eventually(lambda: 'browser' not in clients() and not parked('editor'), 'the next stage takes its place')
    time.sleep(.5)
    assert frame('editor') == [420, 260, 900, 500, True, 0], frame('editor')


def scattered(d):
    """Three windows, each with its own place; two of them parked."""
    d.open('files', 'editor', 'browser')
    d.place('files', 200, 300, 760, 520)
    d.place('editor', 420, 260, 900, 500)
    d.place('browser', 300, 110, 1240, 860)
    frames = {name: frame(name) for name in clients()}
    d.stage(True)
    assert parked('files') and parked('editor')
    return frames


def home(frames):
    eventually(lambda: not any(parked(name) for name in frames), 'windows return')
    time.sleep(.5)
    found = {name: frame(name) for name in frames}
    assert found == frames, (frames, found)


def turned_off(d):
    frames = scattered(d)
    d.stage(False)
    home(frames)


def restarted(d):
    """The shell ends, normally or not, while windows are parked."""
    frames = scattered(d)
    for how in (signal.SIGTERM, signal.SIGKILL):
        d.shell.send_signal(how)
        d.shell.wait(10)
        time.sleep(.5)
        d.start()
        eventually(lambda: sum(parked(name) for name in frames) == 2, 'Stage Manager resumes')
        time.sleep(.5)
        front = next(name for name in frames if not parked(name))
        assert frame(front) == frames[front], (how, front, frames[front], frame(front))
        for name in frames:
            if parked(name):
                d.select(name)
                assert frame(name) == frames[name], (how, name, frames[name], frame(name))
    d.stage(False)
    home(frames)


def monitors(d):
    """A second monitor with another place, size and scale."""
    assert ctl('output', 'create', 'headless', 'STAGE2') == 'ok'
    try:
        lua('hl.monitor({output="STAGE2",mode="1600x1000@60",position="1920x140",scale=1.25})')
        second = eventually(lambda: next((m for m in json.loads(ctl('-j', 'monitors'))
                                          if m['name'] == 'STAGE2' and m['width'] == 1600), None), 'second monitor')
        space = second['activeWorkspace']['id']
        d.open('files', 'editor', 'browser', 'notes')
        for name in ('browser', 'notes'):
            dispatch(f'window.move({{workspace={space},{target(name)},follow=false}})')
        time.sleep(.4)
        places = {'files': (200, 300, 760, 520), 'editor': (420, 260, 900, 500),
                  'browser': (2140, 220, 800, 600), 'notes': (2200, 260, 640, 480)}
        for name, place in places.items():
            d.place(name, *place)
        frames = {name: frame(name) for name in places}
        d.stage(True)
        for _ in range(3):
            for name in ('browser', 'editor', 'notes', 'files'):
                if parked(name):
                    d.select(name)
                assert frame(name) == frames[name], (name, frames[name], frame(name))
        # Chosen while the other monitor has the focus.
        dispatch('focus({monitor="WAYLAND-1"})')
        for name in ('browser', 'notes', 'browser'):
            if parked(name):
                d.select(name)
            assert frame(name) == frames[name], (name, frames[name], frame(name))
        d.stage(False)
        home(frames)
    finally:
        for process in d.apps.values():
            process.kill()
        ctl('output', 'remove', 'STAGE2')
        time.sleep(.5)


def near(pixel, color):
    return all(abs(a - b) < 20 for a, b in zip(pixel, color))


def strip(d):
    """The strip hides under a window that covers it and comes back at the left edge."""
    d.open('files', 'editor', 'browser')
    d.stage(True)
    row = 498  # The first of two cards, in the middle of the desk below the menu bar.
    cards = [tuple(bytes.fromhex(COLORS[name])) for name in ('files', 'editor')]

    def shown():
        pixel = d.shot('strip').getpixel((70, row))
        return any(near(pixel, color) for color in cards)

    def settled(state, label):
        eventually(lambda: shown() == state, label, 4)
        time.sleep(.6)
        assert shown() == state, label
        d.shot('strip-' + label.replace(' ', '-'))

    def edge(label):
        """Point at the left edge, then leave it."""
        before = frame('browser')
        d.pointer(f'at 60 {row}')
        settled(False, label + ', pointer near the edge')
        d.pointer(f'at 0 {row}')
        settled(True, label + ', pointer at the edge')
        d.pointer(f'at 60 {row}')
        settled(True, label + ', pointer on the strip')
        assert frame('browser') == before, (before, frame('browser'))
        d.pointer('at 1500 900')
        settled(False, label + ', pointer away')

    d.place('browser', 300, 110, 1240, 860)
    settled(True, 'free')
    d.place('browser', 60, 110, 1240, 860)
    settled(False, 'covered')
    edge('covered')
    d.place('browser', 60, 800, 1240, 200)
    settled(True, 'window below the strip')
    d.place('browser', 200, 110, 1240, 860)
    settled(True, 'uncovered')
    lua(f'hl._quickintoshWM.zoom("{address("browser")}",false)')
    settled(False, 'maximized')
    edge('maximized')
    lua(f'hl._quickintoshWM.zoom("{address("browser")}",false)')
    settled(True, 'restored')
    assert frame('browser') == [200, 110, 1240, 860, True, 0], frame('browser')
    ipc('qa', 'recents', 'false')
    settled(False, 'recent applications off')
    ipc('qa', 'still', 'true')
    d.pointer(f'at 0 {row}')
    settled(True, 'without animation')
    d.pointer(f'at 70 {row}', 'down', 'up')
    eventually(lambda: parked('browser'), 'a card chosen from the hidden strip')
    ipc('qa', 'still', 'false')
    d.pointer('at 1500 900')
    settled(False, 'after the choice')


CHECKS = [floating, together, tiled, floating_among_tiles, canvas, maximized, fullscreen, closed, turned_off, restarted, strip, monitors]


def main():
    chosen = [check for check in CHECKS if not sys.argv[1:] or check.__name__ in sys.argv[1:]]
    configure()
    desktop, failed = Desktop(), []
    desktop.start()
    for check in chosen:
        desktop.reset()
        try:
            check(desktop)
            print('OK  ', check.__name__, flush=True)
        except (AssertionError, subprocess.SubprocessError, KeyError, StopIteration) as error:
            failed.append(check.__name__)
            line = traceback.extract_tb(error.__traceback__)[-1].lineno
            print('FAIL', check.__name__, f'(line {line})', *error.args, flush=True)
            desktop.shot('failed-' + check.__name__)
            if desktop.shell.poll() is not None:
                desktop.start()
    if failed:
        sys.exit('Failed: ' + ', '.join(failed))
    print('PASS Stage Manager')


main()
