"""Several players at once: the media keys, the Control Center and its list of players (#44).

Real key presses go through the private 1920x1080 compositor with the shortcuts of the desktop.
"""
from pathlib import Path
import argparse, json, os, re, subprocess, tempfile, threading, time

REPO = Path(__file__).resolve().parents[1]
SHELL = '''//@ pragma UseQApplication
import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.services
import qs.ui.topbar.statusarea.controlcenter as CC
ShellRoot {
 id: qa
 @@SHORTCUTS@@
 CC.ControlCenter { id: cc }
 TestCase { id: pointer; when: false; name: "PrivateMediaPointer" }
 function walk(item, visit) { if (!item) return; visit(item); for (const child of item.children || []) walk(child, visit) }
 function named(name) { const found = []; walk(cc.qaWindow?.contentItem ?? null, item => { if (item.objectName === name) found.push(item) }); return found }
 function labels(item) { const found = []; walk(item, child => { if (child.visible && child.text && child.font) found.push(child.text) }); return found }
 IpcHandler {
  target: "qa"
  function open(): void { cc.opened = true }
  function expand(): void { cc.playerExpanded = true }
  function press(name: string, index: int): void { const item = qa.named(name)[index]; pointer.mouseClick(item, name === "player-session" ? 60 : item.width/2, item.height/2) }
  function state(): string {
   return JSON.stringify({active: MprisState.activePlayer?.identity ?? "", title: MprisState.trackTitle, playing: MprisState.isPlaying, length: MprisState.length, seek: MprisState.canSeek,
    players: MprisState.players.map(player => player.identity), tile: [cc.musicTitle, cc.musicPlaying], window: !!cc.qaWindow, sessions: qa.named("player-session").map(item => qa.labels(item)).filter(row => row.length)})
  }
 }
}
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('source', 'environment', 'output'):
        parser.add_argument('--' + name, type=Path, required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, **json.loads(args.environment.read_text()))
    assert env['XDG_RUNTIME_DIR'].startswith('/tmp/qi-i-')

    def ctl(*words):
        return subprocess.check_output(['hyprctl', *words], env=env, text=True, timeout=5)

    # The shortcuts as the desktop has them, for its own shell.
    lua = (REPO/'modules/hyprland-lua/hyprland.lua').read_text()
    keys = lua[lua.index('local function mediaKey('):lua.index('shellBind("XF86MonBrightnessUp"')]
    config = Path(env['QUICKINTOSH_TEST_CONFIG'])
    # wtype makes up its own key codes, so the compositor has to go by what they mean.
    config.write_text(config.read_text() + '\nhl.config({input={resolve_binds_by_sym=true}})\nlocal shellActions, playerctl = {["switcher-next"]=true}, "playerctl"\n' + keys)
    ctl('reload')
    shortcuts = re.findall(r'^\s*(GlobalShortcut \{ appid: "quickintosh"; name: "media-.*\})$', (args.source/'shell.qml').read_text(), re.M)
    assert len(shortcuts) == 3, shortcuts

    with tempfile.TemporaryDirectory(prefix='qi-media-sessions-') as home:
        root, app = Path(home), Path(home)/'app'
        app.mkdir()

        def copy(source, target, path):
            """Link everything except the directories on the way to one file, which is returned for editing."""
            for item in source.iterdir():
                if item.name == path[0]:
                    if len(path) > 1:
                        (target/item.name).mkdir()
                        copy(item, target/item.name, path[1:])
                elif item.name != 'shell.qml':
                    (target/item.name).symlink_to(item)
        place = 'ui/topbar/statusarea/controlcenter/ControlCenter.qml'
        copy(args.source, app, place.split('/'))
        text = (args.source/place).read_text()
        assert text.count('                id: ccWindow\n') == 1
        (app/place).write_text(text.replace('    id: root\n', '    id: root\n    property var qaWindow: null\n', 1)
                               .replace('                id: ccWindow\n', '                id: ccWindow\n                Component.onCompleted: root.qaWindow = ccWindow\n'))
        (app/'shell.qml').write_text(SHELL.replace('@@SHORTCUTS@@', '\n '.join(shortcuts)))
        settings = root/'.config/quickintosh'
        settings.mkdir(parents=True)
        (settings/'shell-config.json').write_text(json.dumps({'general': {'language': 'en'}}))
        env.update(HOME=home, XDG_CONFIG_HOME=home+'/.config', XDG_CACHE_HOME=home+'/cache', XDG_STATE_HOME=home+'/state', XDG_DATA_HOME=home+'/.local/share',
                   DBUS_SYSTEM_BUS_ADDRESS='unix:path=/nonexistent')
        env.pop('DISPLAY', None)
        qs, log = env['QUICKINTOSH_TEST_QS'], args.output/'qml.log'
        received = []
        service = subprocess.Popen(['python3', str(REPO/'tests/fixtures/mpris_sessions.py')], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        threading.Thread(target=lambda: received.extend(line.strip() for line in service.stdout), daemon=True).start()

        def player(action, name):
            service.stdin.write(f'{action} {name}\n')
            service.stdin.flush()

        def ipc(*words):
            return subprocess.check_output([qs, '-p', str(app), 'ipc', 'call', 'qa', *map(str, words)], env=env, text=True, stderr=subprocess.DEVNULL, timeout=8)

        def wait(predicate, what, seconds=10):
            deadline, last = time.monotonic() + seconds, None
            while time.monotonic() < deadline:
                assert shell.poll() is None and service.poll() is None, log.read_text()[-3000:]
                try:
                    last = json.loads(ipc('state'))
                    if predicate(last):
                        return last
                except (ValueError, subprocess.SubprocessError) as error:
                    last = last or repr(error)
                time.sleep(.05)
            raise AssertionError((what, last, received))

        def key(name, *expected):
            """Press a media key; only these commands arrive, and only where they belong."""
            del received[:]
            subprocess.run(['wtype', '-k', name], env=env, check=True, timeout=10)
            deadline = time.monotonic() + 4
            while time.monotonic() < deadline and not received:
                time.sleep(.02)
            time.sleep(.3)
            assert received == list(expected), (name, received, expected, ctl('globalshortcuts'), ctl('configerrors'))

        def shot(name):
            time.sleep(.9)
            subprocess.run(['grim', '-g', '1400,0 520x900', str(args.output/f'{name}.png')], env=env, check=True, timeout=10)

        player('add', 'aaMusic')
        with log.open('w') as stream:
            shell = subprocess.Popen([qs, '-p', str(app)], env=env, stdout=stream, stderr=stream)
        try:
            # The report: an idle player comes first by name and by age, and the browser plays.
            wait(lambda s: s['active'] == 'aaMusic', 'idle player')
            player('add', 'browser')
            player('play', 'browser')
            now = wait(lambda s: s['active'] == 'browser' and s['playing'], 'browser plays')
            assert now['tile'] == ['browser song 0', True] and now['length'] == 0 and not now['seek'], now
            key('XF86AudioNext', 'browser Next')
            wait(lambda s: s['title'] == 'browser song 1' and s['tile'][0] == 'browser song 1', 'next song')
            key('XF86AudioPrev', 'browser Previous')
            key('XF86AudioPlay', 'browser Pause')
            wait(lambda s: s['active'] == 'browser' and not s['playing'], 'paused, and still the one that is shown')
            key('XF86AudioPlay', 'browser Play')
            wait(lambda s: s['active'] == 'browser' and s['playing'], 'resumed')

            # Another one starts and stops.
            player('play', 'aaMusic')
            wait(lambda s: s['active'] == 'aaMusic', 'the last one that started')
            player('pause', 'aaMusic')
            wait(lambda s: s['active'] == 'browser', 'the one that still plays')

            # A player that comes or goes does not disturb the one in front.
            player('add', 'video')
            wait(lambda s: len(s['players']) == 3 and s['active'] == 'browser', 'third player')

            ipc('open')
            wait(lambda s: s['window'], 'Control Center')
            shot('tile')
            ipc('expand')
            wait(lambda s: sorted(row[0] for row in s['sessions']) == ['aaMusic song 0', 'video song 0'], 'the other players')
            shot('players')
            # Its button plays it, which brings it to the front; a click on a row chooses without playing.
            rows = json.loads(ipc('state'))['sessions']
            del received[:]
            ipc('press', 'player-session-play', [row[0] for row in rows].index('video song 0'))
            now = wait(lambda s: s['active'] == 'video' and s['playing'] and len(s['sessions']) == 2, 'played from the list')
            assert received == ['video Play'], received
            ipc('press', 'player-session', [row[0] for row in now['sessions']].index('aaMusic song 0'))
            wait(lambda s: s['active'] == 'aaMusic' and not s['playing'], 'chosen from the list')
            key('XF86AudioNext', 'aaMusic Next')

            player('remove', 'aaMusic')
            wait(lambda s: s['active'] == 'video', 'the chosen one left')
            player('remove', 'video')
            wait(lambda s: s['active'] == 'browser' and not s['sessions'], 'one is left, without a list')
            shot('single')
            player('remove', 'browser')
            wait(lambda s: not s['players'] and s['tile'] == ['Not Playing', False], 'none')
            errors = [line for line in log.read_text().splitlines() if any(word in line for word in ('TypeError', 'ReferenceError', 'Binding loop'))
                      and any(name in line for name in ('MprisState', 'PlayerPanel'))]
            assert not errors, errors
        finally:
            shell.terminate()
            service.kill()
            shell.wait(10)
    print('PASS media keys, the last player heard, the list of players and choosing among them')


if __name__ == '__main__':
    main()
