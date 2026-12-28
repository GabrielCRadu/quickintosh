"""Check navigation focus on the real Wi-Fi page in a private compositor."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time

PROBE = """
 TestCase { id: input; when: false; name: "SettingsRowFocus" }
 function findItem(item, name) {
  if (!item || item.objectName === name) return item
  for (const child of item.children) {
   const hit = findItem(child, name)
   if (hit) return hit
  }
  return null
 }
 IpcHandler{
  function row(action: string): string {
   const row = window.findItem(loader.item, 'wifi-mobile-hotspot')
   if (!row) return '{}'
   const ring = window.findItem(row, 'settings-row-focus')
   if (action === 'tab') { row.nextItemInFocusChain(false).forceActiveFocus(); input.keyClick(Qt.Key_Tab) }
   if (action === 'backtab') { row.nextItemInFocusChain(true).forceActiveFocus(); input.keyClick(Qt.Key_Backtab) }
   if (action === 'search' || action === 'searchClick')
    window.choose({id:'wifi',term:'Mobile Hotspot'}, action === 'search')
   if (action === 'restore') row.forceActiveFocus(Qt.OtherFocusReason)
   if (action === 'move') { input.mouseMove(row, 10, 10); input.mouseMove(row, 20, 10) }
   if (action === 'controller') settingsPad.navigator.select(row)
   if (action === 'pointer') input.mouseClick(window.contentItem, 260, 20, Qt.LeftButton)
   if (action === 'click') input.mouseClick(row, row.width / 2, row.height / 2, Qt.LeftButton)
   return JSON.stringify({border:ring.border.width, left:-ring.x, right:ring.x+ring.width-row.width})
  }
  target:"""


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ('source', 'environment', 'output'):
        parser.add_argument('--' + key, type=Path, required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, **json.loads(args.environment.read_text()))
    assert Path(env['XDG_RUNTIME_DIR']).resolve().is_relative_to('/tmp')
    with tempfile.TemporaryDirectory(prefix='qi-row-') as folder:
        root = Path(folder)
        for item in args.source.iterdir():
            if item.name not in ('settings.qml', 'shell.qml'):
                (root / item.name).symlink_to(item)
        text = (args.source / 'settings.qml').read_text()
        (root / 'shell.qml').write_text(text.replace('import QtQuick\n', 'import QtQuick\nimport QtTest\n', 1)
                                        .replace('IpcHandler{\n  target:', PROBE, 1))
        env.update(HOME=folder, QUICKINTOSH_PAGE='wifi', DBUS_SESSION_BUS_ADDRESS='unix:path=/nonexistent')
        for key in ('CONFIG', 'CACHE', 'STATE', 'DATA'):
            env[f'XDG_{key}_HOME'] = folder + '/' + key.lower()
        env.pop('DISPLAY', None)
        command = [env['QUICKINTOSH_TEST_QS'], '-p', folder]
        log = args.output / 'settings.log'
        with log.open('w') as output:
            app = subprocess.Popen(command, env=env, stdout=output, stderr=output)

        def ipc(*args):
            return subprocess.check_output([*command, 'ipc', 'call', 'settingsWindow', *args],
                                           env=env, text=True, stderr=subprocess.DEVNULL, timeout=5)

        try:
            for _ in range(150):
                assert app.poll() is None, log.read_text()[-2500:]
                try:
                    if json.loads(ipc('row', 'initial')):
                        break
                except (subprocess.CalledProcessError, ValueError):
                    pass
                time.sleep(.1)
            else:
                raise AssertionError(log.read_text()[-2500:])
            time.sleep(.5)
            for action, width in [('initial', 0), ('restore', 0), ('tab', 2), ('pointer', 0), ('backtab', 2),
                                  ('move', 0), ('controller', 0), ('pointer', 0), ('tab', 2)]:
                state = json.loads(ipc('row', action))
                assert state == dict(border=width, left=8, right=8), (action, state)
            for action, width in [('searchClick', 0), ('search', 2)]:
                ipc('row', 'pointer')
                ipc('row', action)
                time.sleep(.3)
                state = json.loads(ipc('row', 'check'))
                assert state['border'] == width, (action, state)
            ipc('row', 'click')
            time.sleep(.3)
            state = json.loads(ipc('state'))
            assert state['page'] == 'hotspot', state
        finally:
            if app.poll() is None:
                app.terminate()
                app.wait(timeout=5)


if __name__ == '__main__':
    main()
