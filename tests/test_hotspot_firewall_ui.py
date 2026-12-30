"""The Mobile Hotspot page offers to let the hotspot through the firewall, in a private compositor."""
import argparse
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time

PROBE = """
 TestCase { id: input; when: false; name: "HotspotFirewall" }
 function findItem(item, matches) {
  if (!item || !item.visible) return null
  if (matches(item)) return item
  for (const child of item.children) {
   const hit = findItem(child, matches)
   if (hit) return hit
  }
  return null
 }
 IpcHandler{
  function firewall(click: bool): string {
   const row = window.findItem(loader.item, i => i.objectName === 'settings-row-Firewall')
   const button = row && window.findItem(row, i => i.text === 'Allow…' && i.clicked !== undefined)
   const master = window.findItem(loader.item, i => i.objectName === 'settings-row-Mobile Hotspot')
   if (click) input.mouseClick(button, button.width / 2, button.height / 2, Qt.LeftButton)
   return JSON.stringify({offered: !!button, enabled: !!button && button.enabled,
                          master: master ? master.available : null, summary: master ? master.description : ''})
  }
  target:"""

# hotspot.py with the answers of a computer whose ufw blocks the hotspot until it is allowed.
BACKEND = '''
import json, pathlib, sys
here = pathlib.Path(__file__).resolve().parent
with (here / 'asked').open('a') as log:
    log.write(sys.argv[1] + '\\n')
if sys.argv[1] == 'allow-firewall':
    (here / 'allowed').touch()
blocked = not (here / 'allowed').exists()
print(json.dumps(dict(available=not blocked, reason='firewall' if blocked else '', firewall=blocked, active=False,
    starting=False, adapter='wlan0', source=dict(device='enp3s0', kind='ethernet', connection='Wired connection 1'),
    sources=[], sourceChoice='', ssid='Studio 1234', password='abcdefgh23', band='any', autoOff=True,
    bands={'any': True, '2.4': True, '5': True}, clients=[], idleSeconds=300, installCommand=[])))
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for key in ('source', 'environment', 'output'):
        parser.add_argument('--' + key, type=Path, required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, **json.loads(args.environment.read_text()))
    assert Path(env['XDG_RUNTIME_DIR']).resolve().is_relative_to('/tmp')
    with tempfile.TemporaryDirectory(prefix='qi-hotspot-') as folder:
        root = Path(folder)
        for item in args.source.iterdir():
            if item.name not in ('settings.qml', 'shell.qml', 'services'):
                (root / item.name).symlink_to(item)
        services = root / 'services'
        services.mkdir()
        for item in (args.source / 'services').iterdir():
            if item.name != 'hotspot.py':
                (services / item.name).symlink_to(item)
        (services / 'hotspot.py').write_text(BACKEND)
        text = (args.source / 'settings.qml').read_text()
        (root / 'shell.qml').write_text(text.replace('import QtQuick\n', 'import QtQuick\nimport QtTest\n', 1)
                                        .replace('IpcHandler{\n  target:', PROBE, 1))
        env.update(HOME=folder, QUICKINTOSH_PAGE='hotspot', DBUS_SESSION_BUS_ADDRESS='unix:path=/nonexistent')
        for key in ('CONFIG', 'CACHE', 'STATE', 'DATA'):
            env[f'XDG_{key}_HOME'] = folder + '/' + key.lower()
        env.pop('DISPLAY', None)
        command = [env['QUICKINTOSH_TEST_QS'], '-p', folder]
        log = args.output / 'settings.log'
        with log.open('w') as output:
            app = subprocess.Popen(command, env=env, stdout=output, stderr=output)

        def firewall(click=False):
            return json.loads(subprocess.check_output([*command, 'ipc', 'call', 'settingsWindow', 'firewall', str(click).lower()],
                                                      env=env, text=True, stderr=subprocess.DEVNULL, timeout=5))

        def until(matches):
            state = None
            for _ in range(150):
                assert app.poll() is None, log.read_text()[-2500:]
                try:
                    state = firewall()
                    if matches(state):
                        return state
                except (subprocess.CalledProcessError, ValueError):
                    pass
                time.sleep(.1)
            raise AssertionError((state, log.read_text()[-2500:]))

        try:
            state = until(lambda s: s['offered'] and s['enabled'])
            assert state['master'] is False and 'ufw' in state['summary'], state
            time.sleep(.5)
            subprocess.run(['grim', str(args.output / 'blocked.png')], env=env, check=True, timeout=15)
            firewall(click=True)
            state = until(lambda s: not s['offered'])
            assert state['master'] is True and 'ufw' not in state['summary'], state
            time.sleep(.5)
            subprocess.run(['grim', str(args.output / 'allowed.png')], env=env, check=True, timeout=15)
            assert (services / 'asked').read_text().split().count('allow-firewall') == 1
            text = log.read_text()
            for issue in ('ReferenceError:', 'TypeError:', 'Cannot assign'):
                assert issue not in text, text[-2500:]
        finally:
            if app.poll() is None:
                app.terminate()
                app.wait(timeout=5)


if __name__ == '__main__':
    main()
