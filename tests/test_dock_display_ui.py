"""The Dock on a display of its own, and hidden until the pointer reaches its edge (#42).

Two displays on a private 1920x1080 compositor, as in the report: a large one and the laptop's to its right.
"""
from pathlib import Path
import argparse, json, os, subprocess, tempfile, time

SHELL = '''//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import qs.ui.dock
ShellRoot {
 id: qa
 FloatingWindow { visible: qa.window; title: "Application"; color: "#00ff00"; implicitWidth: 700; implicitHeight: 400 }
 property bool window: false
 Dock {}
 property var settings: null
 Component { id: settingsComponent; ReviewSettings {} }
 function walk(item, visit) { if (!item) return; visit(item); for (const child of item.children || []) walk(child, visit) }
 function named(name) { let found = null; walk(qa.settings?.contentItem ?? null, item => { if (item.objectName === name) found = item }); return found }
 IpcHandler {
  target: "qa"
  function dock(options: string): void { const values = JSON.parse(options); for (const key in values) ShellConfig.options.dockAppearance[key] = values[key] }
  function options(): string { const dock = ShellConfig.options.dockAppearance; return JSON.stringify({display: dock.display, alwaysHide: dock.alwaysHide, hoverToReveal: dock.hoverToReveal}) }
  function window(shown: bool): void { qa.window = shown }
  function settings(shown: bool): void { if (!qa.settings) qa.settings = settingsComponent.createObject(null); qa.settings.visible = shown }
  function rows(): string {
   const display = qa.named("dock-display"), hide = qa.named("dock-always-hide")
   if (!display) qa.settings.navigate("desktop")
   return JSON.stringify({choices: display?.choices ?? null, selection: display?.selection ?? -1, shown: display?.visible ?? false, hide: hide?.visible ?? false, hides: hide?.checked ?? null})
  }
  function pick(index: int): void { qa.named("dock-display").picked(index) }
  function hide(value: bool): void { qa.named("dock-always-hide").toggled(value) }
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
    with tempfile.TemporaryDirectory(prefix='qi-dock-display-') as home:
        root, app = Path(home), Path(home)/'app'
        app.mkdir()
        for item in args.source.iterdir():
            if item.name not in ('shell.qml', 'qmldir'):
                (app/item.name).symlink_to(item)
        (app/'shell.qml').write_text(SHELL)
        (app/'ReviewSettings.qml').write_text((args.source/'settings.qml').read_text())
        (app/'qmldir').write_text((args.source/'qmldir').read_text() + '\nReviewSettings ReviewSettings.qml\n')
        config = root/'.config/quickintosh'
        config.mkdir(parents=True)
        (config/'shell-config.json').write_text(json.dumps({'general': {'language': 'en'}, 'dockAppearance': {'position': 'right', 'hideDelay': 200}}))
        env.update(HOME=home, XDG_CONFIG_HOME=home+'/.config', XDG_CACHE_HOME=home+'/cache', XDG_STATE_HOME=home+'/state', XDG_DATA_HOME=home+'/.local/share',
                   DBUS_SESSION_BUS_ADDRESS='unix:path=/nonexistent', DBUS_SYSTEM_BUS_ADDRESS='unix:path=/nonexistent')
        env.pop('DISPLAY', None)
        qs, log = env['QUICKINTOSH_TEST_QS'], args.output/'qml.log'

        def call(*words):
            return subprocess.check_output([qs, '-p', str(app), 'ipc', 'call', *map(str, words)], env=env, text=True, stderr=subprocess.DEVNULL, timeout=8)

        def ctl(*words):
            return subprocess.check_output(['hyprctl', *words], env=env, text=True, timeout=5)

        def dispatch(expression):
            result = ctl('eval', f'hl.dispatch({expression})')
            assert result.strip() == 'ok', (expression, result)

        def wait(read, predicate, what, seconds=10):
            deadline, last = time.monotonic() + seconds, None
            while time.monotonic() < deadline:
                assert shell.poll() is None, log.read_text()[-3000:]
                try:
                    last = read()
                    if predicate(last):
                        return last
                except (ValueError, KeyError, TypeError, subprocess.SubprocessError) as error:
                    last = last or repr(error)
                time.sleep(.05)
            raise AssertionError((what, last))

        def dock(**expected):
            return wait(lambda: json.loads(call('dock', 'state')), lambda s: all(s[key] == value for key, value in expected.items()), expected)

        def stays(seconds=1, **expected):
            deadline = time.monotonic() + seconds
            while time.monotonic() < deadline:
                now = json.loads(call('dock', 'state'))
                assert all(now[key] == value for key, value in expected.items()), (expected, now)

        def options(**values):
            call('qa', 'dock', json.dumps(values))

        def point(x, y):
            dispatch(f'hl.dsp.cursor.move({{x={x},y={y}}})')

        def second(present):
            if not present:
                assert ctl('output', 'remove', 'LAPTOP').strip() == 'ok'
                return
            assert ctl('output', 'create', 'headless', 'LAPTOP').strip() == 'ok'
            ctl('eval', 'hl.monitor({output="LAPTOP",mode="1280x800@60",position="1920x280",scale=1})')

        def displays():
            return {monitor['name']: monitor for monitor in json.loads(ctl('-j', 'monitors'))}

        # Nothing is hovered on a seat without a pointer.
        pointer = subprocess.Popen([os.environ['QI_PRIVATE_POINTER']], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        pointer.stdin.write('at 600 500\n')
        pointer.stdin.flush()
        assert pointer.stdout.readline().strip() == 'ok'
        ctl('dismissnotify')
        large = next(iter(displays()))
        second(True)
        with log.open('w') as stream:
            shell = subprocess.Popen([qs, '-p', str(app)], env=env, stdout=stream, stderr=stream)
        try:
            dispatch(f'hl.dsp.focus({{monitor="{large}"}})')
            point(600, 500)
            # Without a choice nothing changed: it follows the active display and an empty desktop shows it.
            dock(monitor=large, visible=True)
            point(2400, 600)
            dock(monitor='LAPTOP', visible=True)
            point(600, 500)
            dock(monitor=large, visible=True)

            # On its own display whichever is active.
            options(display='LAPTOP')
            dock(monitor='LAPTOP', visible=True)
            assert displays()[large]['focused']
            layers = json.loads(ctl('-j', 'layers'))
            places = {name: [row for level in data['levels'].values() for row in level if row['namespace'] == 'quickshell:dock'] for name, data in layers.items()}
            assert len(places['LAPTOP']) == 1 and not places[large], places
            time.sleep(1)
            subprocess.run(['grim', str(args.output/'own-display.png')], env=env, check=True, timeout=10)

            # A fullscreen application on the other display does not take it away.
            options(hoverToReveal=False)
            call('qa', 'window', 'true')
            wait(lambda: json.loads(ctl('-j', 'activewindow')), lambda window: window.get('title') == 'Application', 'window')
            dispatch('hl.dsp.window.fullscreen({action="set"})')
            wait(lambda: json.loads(ctl('-j', 'activewindow')), lambda window: window['fullscreen'] > 0, 'fullscreen')
            stays(monitor='LAPTOP', visible=True)
            call('qa', 'window', 'false')

            # Hidden on an empty desktop until the pointer is at its edge; the same edge of the other display does nothing.
            options(hoverToReveal=True, alwaysHide=True)
            dock(visible=False)
            point(1919, 540)
            stays(visible=False)
            point(2400, 600)
            stays(visible=False)
            point(3199, 680)
            dock(visible=True, monitor='LAPTOP')
            stays(.8, visible=True)
            time.sleep(.3)
            subprocess.run(['grim', str(args.output/'revealed.png')], env=env, check=True, timeout=10)
            point(2400, 600)
            dock(visible=False)
            point(600, 500)
            stays(.5, visible=False)
            subprocess.run(['grim', str(args.output/'hidden.png')], env=env, check=True, timeout=10)

            # Unplugged, it comes to the display that is left; plugged in again, it returns.
            options(alwaysHide=False)
            second(False)
            dock(monitor=large, visible=True)
            second(True)
            dock(monitor='LAPTOP', visible=True)

            # Settings.
            call('qa', 'settings', 'true')
            rows = lambda: json.loads(call('qa', 'rows'))
            saved = lambda: json.loads(call('qa', 'options'))
            wait(rows, lambda r: r['shown'] and r['choices'] == ['Active display', large, 'LAPTOP'] and r['selection'] == 2 and r['hide'] and r['hides'] is False, 'rows')
            time.sleep(1)
            subprocess.run(['grim', '-o', large, str(args.output/'settings.png')], env=env, check=True, timeout=10)
            call('qa', 'pick', 0)
            wait(saved, lambda s: s['display'] == '', 'active display')
            call('qa', 'pick', 1)
            wait(saved, lambda s: s['display'] == large, 'a display')
            dock(monitor=large)
            call('qa', 'hide', 'true')
            wait(saved, lambda s: s['alwaysHide'], 'always hidden')
            options(hoverToReveal=False)
            wait(rows, lambda r: not r['hide'], 'nothing to choose for a Dock that never hides')
            dock(visible=True)
            errors = [line for line in log.read_text().splitlines() if any(word in line for word in ('TypeError', 'ReferenceError', 'Binding loop'))
                      and any(name in line for name in ('tahoedock', 'DockPage', 'ui/dock'))]
            assert not errors, errors
        finally:
            shell.terminate()
            pointer.kill()
            shell.wait(10)
    print('PASS the Dock on its own display, hidden until its edge is reached, unplugged and chosen in Settings')


if __name__ == '__main__':
    main()
