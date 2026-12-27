"""Exercise quickintosh-terminal and the shipped zoom policy with real Wayland clients."""
import json
import subprocess
import time
from check_title_bars_ui import Pointer, box, clients, ctl, eventually, place


def evaluate(script):
    result = ctl('eval', script)
    assert result == 'ok', (script, result)


def main():
    evaluate('''greenMode="tiled"
        dofile("/repo/modules/hyprland-lua/macos-windows.lua").install(hl,
            function(ws) return greenMode end,function() end,"/tmp")
        hl.config({animations={enabled=false},general={border_size=0}})''')
    ctl("dismissnotify")
    pointer = Pointer()
    processes = []

    def launch(name):
        processes.append(subprocess.Popen(['foot', '-a', name, '-o', 'csd.preferred=server', 'sleep', '180']))
        eventually(lambda: name in clients(), name)
        time.sleep(.25)

    def click(name):
        time.sleep(.55)  # Wait for the client to commit its new surface and decoration.
        x, y, _, _ = box(name)
        pointer.click(x + 58, y - 15)

    try:
        launch('green.one')
        name = 'green.one'
        initial = box(name)
        click(name)
        client = clients()[name]
        assert client['floating'] and client['fullscreen'] == 0, client
        assert box(name)[2:] == [1100, 780], box(name)
        place(name, 220, 160, 880, 540)
        click(name)
        eventually(lambda: box(name) == initial and not clients()[name]['floating'], 'retile')
        click(name)
        eventually(lambda: box(name) == [220, 160, 880, 540], 'remember position')
        click(name)
        # A double-click on the title uses exactly the same action as green.
        pointer('at 650 35', 'down', 'up', 'down', 'up')
        eventually(lambda: clients()[name]['floating'], 'double click')
        address = clients()[name]['address']
        evaluate('assert(hl._quickintoshWM.minimize("%s"))' % address)
        eventually(lambda: clients()[name]['workspace']['name'].startswith('special:hidden_'), 'minimized')
        evaluate('assert(hl._quickintoshWM.restore("%s"))' % address)
        eventually(lambda: clients()[name]['workspace']['name'] == '1', 'restored')
        click(name)
        eventually(lambda: box(name) == initial, 'retile after minimizing')
        evaluate('greenMode="scrolling";hl.workspace_rule({workspace="1",layout="scrolling"})')
        time.sleep(.4)
        column = box(name)
        click(name)
        eventually(lambda: clients()[name]['fullscreen'] == 1, 'single scrolling column')
        click(name)
        eventually(lambda: box(name) == column and not clients()[name]['fullscreen'], 'restore column')
        evaluate('greenMode="tiled";hl.workspace_rule({workspace="1",layout="dwindle"})')
        launch('green.two')
        for layout in ('dwindle', 'scrolling'):
            evaluate('greenMode="%s";hl.workspace_rule({workspace="1",layout="%s"})' %
                     ('tiled' if layout == 'dwindle' else layout, layout))
            time.sleep(.3)
            frames = {key: box(key) for key in clients()}
            click(name)
            eventually(lambda: clients()[name]['fullscreen'] == 1, 'maximize ' + layout)
            click(name)
            eventually(lambda: all(box(k) == v for k, v in frames.items()), 'restore ' + layout)
            assert not clients()[name]['floating']
        evaluate('hl.workspace_rule({workspace="1",layout="dwindle"})')
        for mode in ('macos', 'canvas'):
            evaluate('greenMode="%s";hl.dispatch(hl.dsp.window.float({action="enable",window="address:%s"}))'
                     % (mode, clients()[name]['address']))
            place(name, 330, 220, 810, 530)
            evaluate('hl.dispatch(hl.dsp.focus({window="address:%s"}))' % address)
            click(name)
            eventually(lambda: clients()[name]['fullscreen'] == 1, 'maximize ' + mode)
            click(name)
            eventually(lambda: box(name) == [330, 220, 810, 530], 'restore ' + mode)
        processes.pop().terminate()
        eventually(lambda: len(clients()) == 1, 'only one client')
        for mode, x in [('canvas', -160), ('macos', 330)]:
            evaluate('greenMode="%s"' % mode)
            place(name, x, 220, 810, 530)
            evaluate('hl._quickintoshWM.zoom("%s",false,30)' % address)
            eventually(lambda: clients()[name]['fullscreen'] == 1, 'single ' + mode)
            click(name)
            eventually(lambda: box(name) == [x, 220, 810, 530], 'restore single ' + mode)
        # The restore rectangle must fit a smaller monitor, including the title.
        evaluate('greenMode="macos"')
        click(name)
        assert ctl('output', 'create', 'headless', 'GREEN2') == 'ok'
        evaluate('hl.monitor({output="GREEN2",mode="800x600@60",position="1920x0",scale=1})')
        def secondary():
            return next((m for m in json.loads(ctl('-j','monitors')) if m['name']=='GREEN2' and m['width']==800), None)
        monitor = eventually(secondary, 'second monitor')
        evaluate('hl.dispatch(hl.dsp.window.move({workspace=%s,window="address:%s",follow=false}))'
                 % (monitor['activeWorkspace']['id'], address))
        eventually(lambda: box(name)[0] >= 1920, 'move to smaller monitor')
        evaluate('hl._quickintoshWM.zoom("%s",false,30)' % address)
        x, y, width, height = box(name)
        assert x >= 1920 and x + width <= 2720 and y >= 30 and y + height <= 600, box(name)
        print('PASS green button in four modes, minimize and monitor change')
    finally:
        for child in processes:
            child.terminate()
        pointer.process.stdin.close()


if __name__ == '__main__':
    main()
