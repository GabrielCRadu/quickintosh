"""The lg_* desktop widgets on a private desktop: every size draws, the clocks tell the
right time, lyrics follow the song and a second hand rests between two seconds."""
import json
import os
from pathlib import Path
import subprocess as sp
import tempfile
import time

from PIL import Image, ImageDraw

QML = """import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.components.glass
import qs.services
import qs.ui.widgets
import qs.ui.widgets.types
ShellRoot {
    id: root
    property var items: []
    property int frames: 0
    PanelWindow {
        id: win
        anchors { top:true; bottom:true; left:true; right:true }
        color:"#347975"
        Image { anchors.fill:parent; source:"file://" + Quickshell.env("LIQUID_WALLPAPER"); fillMode:Image.PreserveAspectCrop }
        GlassBackdrop {
            id: scene
            element:"widgets"; wallpaperPath:Quickshell.env("LIQUID_WALLPAPER"); screenSize:Qt.size(win.width, win.height)
            captureWindows:false; gateEnabled:false; showDesktopWidgets:false; wholeScreen:true
            Component.onCompleted: WidgetState.desktopBackdrop=scene
        }
        Repeater {
            model: root.items
            WidgetView {
                required property var modelData
                property var bounds: WidgetState.desktopSize(modelData)
                width:bounds.w; height:bounds.h; x:modelData.x; y:modelData.y
                desktopWidget:true
                widgetData:modelData
            }
        }
        LgSyncedLyricsView {
            id: lyrics
            visible:false; width:300; height:200; synced:true
            lines:LyricsState.parseLrc("[00:01.00]one\\n[00:05.00]two\\n[20:00.00]three")
        }
        Row {
            id: bluetooth
            property string theme: ""
            visible:theme !== ""; x:10; y:10; spacing:10
            Repeater {
                id: cards
                // No adapter, off, nothing connected, one device, two, and a device whose name is markup.
                model: [[false, false, []], [true, false, []], [true, true, []], [true, true, ["AirPods Pro"]],
                    [true, true, ["A keyboard with a long name", "Mouse"]], [true, true, ["<img src='file:///markup-in-a-name.png'>"]]]
                LgBluetoothWidget {
                    required property var modelData
                    width:153; height:153; desktopWidget:true
                    widgetData:({type:"lg_bluetooth", size:"s", theme:bluetooth.theme})
                    look:({theme:bluetooth.theme, glass:bluetooth.theme === "glass", light:bluetooth.theme === "light"})
                    mockAdapterPresent:modelData[0]; mockEnabled:modelData[1]; mockConnected:Array.from(modelData[2])
                }
            }
        }
        LgWorldClock { id: world; cities:[{name:"Kolkata",tz:"Asia/Kolkata"},{name:"Nowhere",tz:"no/zone"}] }
        Connections { target:lyrics.Window.window; function onFrameSwapped() { root.frames++ } }
    }
    IpcHandler {
        target:"qa"
        function init():void { WidgetState.areaWidth=1440; WidgetState.areaHeight=1000 }
        function catalog():string {
            const rows=[]
            for (const t of WidgetRegistry.types) if (t.type.startsWith("lg_")) for (const size of t.sizes) rows.push({type:t.type,size})
            return JSON.stringify(rows)
        }
        function load(data:string):void { root.items=JSON.parse(data).items }
        function bluetooth(theme:string):void { root.items=[]; bluetooth.theme=theme }
        function enabled(card:int):bool { return cards.itemAt(card).btEnabled }
        function line(at:real):int { lyrics.currentPositionSec=at; return lyrics._currentIndex }
        function cities():string { return JSON.stringify(world.entries) }
        function change():void { world.cities=[{name:"Tokyo",tz:"Asia/Tokyo"}]; world.cities=[{name:"Lima",tz:"America/Lima"}] }
        function frames():int { return root.frames }
    }
}
"""


def main():
    src = Path(os.environ['QUICKINTOSH_TEST_SOURCE']).resolve()
    out = Path(os.environ['QUICKINTOSH_REVIEW_DIR'])
    out.mkdir(parents=True, exist_ok=True)
    assert all(Path(os.environ[k]).resolve().is_relative_to('/tmp') for k in ('HOME', 'XDG_RUNTIME_DIR'))
    with tempfile.TemporaryDirectory() as folder, (out / 'liquid.log').open('w') as log:
        app = Path(folder)
        for entry in src.iterdir():
            if entry.name != 'shell.qml':
                (app / entry.name).symlink_to(entry)
        (app / 'shell.qml').write_text(QML)
        cmd = [os.environ['QUICKINTOSH_TEST_QS'], '-p', str(app)]
        # Stripes show at a glance whether the glass bends what is behind it.
        wallpaper = Image.new('RGB', (1920, 1080), '#1d4f91')
        draw = ImageDraw.Draw(wallpaper)
        for x in range(0, 1920, 48):
            draw.rectangle((x, 0, x + 23, 1080), fill='#e08a3c')
        wallpaper.save(app / 'wallpaper.png')
        shell = sp.Popen(cmd, stdout=log, stderr=log, env=dict(os.environ, LIQUID_WALLPAPER=str(app / 'wallpaper.png')))

        def call(*args):
            return sp.check_output(cmd + ['ipc', 'call', 'qa', *map(str, args)], stderr=log, text=True, timeout=6).strip()

        def eventually(check, label):
            until = time.monotonic() + 12
            while time.monotonic() < until:
                try:
                    if value := check():
                        return value
                except sp.CalledProcessError:
                    assert shell.poll() is None, (out / 'liquid.log').read_text()[-900:]
                time.sleep(.1)
            raise AssertionError(label)

        def show(items):
            call('load', json.dumps({'items': items}))

        try:
            catalog = json.loads(eventually(lambda: call('catalog'), 'start'))
            call('init')
            assert len({row['type'] for row in catalog}) == 11, catalog
            for theme in ('glass', 'dark', 'light'):
                x, y, items = 10, 10, []
                for n, row in enumerate(catalog):
                    width = 340 if row['size'] == 'm' else 170
                    if x + width > 1430:
                        x, y = 10, y + 180
                    items.append(dict(row, id=f'w{n}', x=x, y=y, theme=theme))
                    x += width
                show(items)
                time.sleep(1.2)
                sp.run(['grim', str(out / f'liquid-{theme}.png')], check=True, timeout=10)

            for theme in ('glass', 'dark', 'light'):
                call('bluetooth', theme)
                time.sleep(1.2)
                sp.run(['grim', str(out / f'bluetooth-{theme}.png')], check=True, timeout=10)
            # Only the symbol of the fourth card, which starts 499 pixels from the left, turns Bluetooth off and on.
            with sp.Popen([os.environ['QUICKINTOSH_TEST_PRIVATE_POINTER']], stdin=sp.PIPE, stdout=sp.PIPE, text=True) as pointer:
                def click(x, y):
                    for _ in range(6):
                        at = json.loads(sp.check_output(['hyprctl', '-j', 'cursorpos'], text=True))
                        if abs(at['x'] - x) < 1 and abs(at['y'] - y) < 1:
                            break
                        send(f"move {x - at['x']} {y - at['y']}")
                    send('down')
                    send('up')
                    time.sleep(.3)
                    return call('enabled', 3)

                def send(command):
                    pointer.stdin.write(command + '\n')
                    pointer.stdin.flush()
                    assert pointer.stdout.readline().strip() == 'ok', command
                    time.sleep(.06)
                clicks = {'symbol': click(540, 58), 'symbol again': click(540, 58), 'name': click(530, 120),
                          'device': click(540, 138), 'empty corner': click(630, 40)}
                pointer.stdin.close()
            assert clicks == {'symbol': 'false', 'symbol again': 'true', 'name': 'true', 'device': 'true', 'empty corner': 'true'}, clicks
            call('bluetooth', '')
            assert 'markup-in-a-name' not in (out / 'liquid.log').read_text(), 'a device name was read as markup'

            assert [call('line', at) for at in (0, 2, 6, 1300)] == ['-1', '0', '1', '2']

            india, nowhere = eventually(lambda: (c := json.loads(call('cities'))) and c[1]['offsetLabel'] == 'Invalid time zone' and c, 'cities')
            now = time.time() + 5.5 * 3600
            minutes = (india['hourAngle'] * 2 - now / 60 % 720 + 360) % 720 - 360
            assert abs(minutes) < 2, (india, now)
            call('change')  # The second choice arrives while the first is looked up.
            lima = lambda: (json.loads(call('cities'))[0]['hourAngle'] * 2 - (time.time() - 5 * 3600) / 60 % 720 + 360) % 720 - 360
            eventually(lambda: abs(lima()) < 2, 'cities changed during a lookup')

            def frames(smooth):
                show([dict(type='lg_clock_analog', size='s', id='c', x=10, y=10, lgSmoothSeconds=smooth)])
                time.sleep(1.5)
                before = int(call('frames'))
                time.sleep(4)
                return int(call('frames')) - before
            resting, sweeping = frames(False), frames(True)
            print('frames in 4 s: ticking', resting, 'sweeping', sweeping, flush=True)
            assert resting <= 12 < sweeping
            errors = [line for line in (out / 'liquid.log').read_text().splitlines()
                      if any(t in line for t in ('Binding loop', 'TypeError', 'ReferenceError', 'Cannot assign', 'Unable to assign', 'ShaderEffect'))]
            assert not errors, errors[:5]
            print('PASS', len(catalog), 'liquid widgets', flush=True)
        finally:
            shell.terminate()
            shell.wait(timeout=6)


if __name__ == '__main__':
    main()
