"""Docker without Docker Desktop has a tray icon with Open and Quit, in a private Hyprland.

The real tray, service files in a private folder and a stand-in systemctl: nothing on the host is stopped.
"""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

assert all(Path(os.environ[k]).resolve().is_relative_to('/tmp') for k in ('HOME', 'XDG_RUNTIME_DIR'))
SHELL = Path(os.environ['QUICKINTOSH_TEST_SOURCE'])
QS = os.environ['QUICKINTOSH_TEST_QS']
OUT = Path(os.environ['QUICKINTOSH_REVIEW_DIR'])
OUT.mkdir(parents=True, exist_ok=True)
FIXTURE = '''import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.ui.topbar.statusarea.systemtray
ShellRoot {
    id: root
    TestCase { id: driver; when: false }
    PanelWindow {
        id: bar
        anchors { top: true; left: true; right: true }
        implicitHeight: 32; color: "#305080"
        SystemTray { id: tray; anchors { right: parent.right; rightMargin: 200; verticalCenter: parent.verticalCenter } hostWindow: bar }
    }
    function icon() { return driver.findChild(tray, "background-app-docker") }
    IpcHandler {
        target: "qa"
        function state(): string {
            const button = root.icon()
            const place = item => { const p = item.mapToItem(null, item.width / 2, item.height / 2); return [Math.round(p.x), Math.round(p.y)] }
            const rows = {}
            const menu = button?.menuOpen ? driver.findChild(Array.from(button.children).find(child => child.item?.contentItem)?.item.contentItem ?? null, "background-app-menu") : null
            if (menu) for (const name of ["open", "quit", "cancel", "stop"]) {
                const row = driver.findChild(menu, "background-app-" + name)
                if (row?.visible) rows[name] = place(row)
            }
            return JSON.stringify({apps: BackgroundApps.apps.map(app => app.id), icon: button ? place(button) : null, open: button?.menuOpen, rows: rows})
        }
        function light(on: bool): void { Theme.setMode(on ? "light" : "dark") }
    }
}
'''


def main():
    processes = []
    with tempfile.TemporaryDirectory() as tmp, (OUT / 'shell.log').open('w') as log:
        root = Path(tmp)
        app, services, tools = root / 'app', root / 'cgroup', root / 'bin'
        app.mkdir()
        tools.mkdir()
        for entry in SHELL.iterdir():
            if entry.name not in ('shell.qml', 'services'):
                (app / entry.name).symlink_to(entry)
        shutil.copytree(SHELL / 'services', app / 'services', symlinks=True)
        service = app / 'services/BackgroundApps.qml'
        service.parent.chmod(0o755)
        service.chmod(0o644)
        text = service.read_text()
        assert text.count('"/sys/fs/cgroup"') == 1 and 'interval: 5000' in text
        service.write_text(text.replace('"/sys/fs/cgroup"', json.dumps(str(services))).replace('interval: 5000', 'interval: 300'))
        (app / 'shell.qml').write_text(FIXTURE)
        # Stops the "service" as systemd does: its folder goes away.
        (tools / 'systemctl').write_text(f'#!/bin/sh\necho "$@" >> {root}/calls\nrm -r {services}/system.slice/docker.service\n')
        (tools / 'viewer').write_text(f'#!/bin/sh\ntouch {root}/opened\n')
        for tool in tools.iterdir():
            tool.chmod(0o755)
        entries = Path.home() / '.local/share/applications'
        entries.mkdir(parents=True, exist_ok=True)
        (entries / 'docker-desktop.desktop').write_text(f'[Desktop Entry]\nType=Application\nName=Docker Desktop\nExec={tools}/viewer\n')
        env = dict(os.environ, PATH=f"{tools}:{os.environ['PATH']}")
        processes.append(subprocess.Popen([QS, '-p', app], stdout=log, stderr=log, env=env))
        pointer = subprocess.Popen([os.environ['QUICKINTOSH_TEST_PRIVATE_POINTER']], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
        processes.append(pointer)

        def click(at):
            for line in (f'at {at[0]} {at[1]}', 'down', 'up'):
                pointer.stdin.write(line + '\n')
                pointer.stdin.flush()
                assert pointer.stdout.readline() == 'ok\n', line
                time.sleep(.15)

        def state(check, label):
            until, now = time.monotonic() + 15, None
            while time.monotonic() < until:
                reply = subprocess.run([QS, '-p', app, 'ipc', 'call', 'qa', 'state'], capture_output=True, text=True, timeout=8)
                if reply.returncode == 0 and check(now := json.loads(reply.stdout)):
                    time.sleep(.3)
                    return json.loads(subprocess.run([QS, '-p', app, 'ipc', 'call', 'qa', 'state'], capture_output=True, text=True, timeout=8, check=True).stdout)
                time.sleep(.1)
            shot('failed')
            raise AssertionError((label, now, (OUT / 'shell.log').read_text()[-3000:]))

        def shot(name):
            subprocess.run(['grim', '-g', '1400,0 520x200', str(OUT / f'{name}.png')], check=True, timeout=10)

        try:
            assert state(lambda s: True, 'started')['icon'] is None, 'Docker is not running'
            docker = services / 'system.slice/docker.service'
            docker.mkdir(parents=True)
            (docker / 'cgroup.events').write_text('populated 1\nfrozen 0\n')
            icon = state(lambda s: s['icon'] and s['icon'][0] > 0, 'an icon while it runs')['icon']
            shot('icon')
            click(icon)
            rows = state(lambda s: 'quit' in s['rows'], 'menu')['rows']
            assert set(rows) == {'open', 'quit'}, rows
            shot('menu')
            click(rows['open'])
            until = time.monotonic() + 8
            while not (root / 'opened').exists():
                assert time.monotonic() < until, 'Open'
                time.sleep(.1)
            # Quit explains and asks before anything is stopped.
            for answer in ('cancel', 'stop'):
                state(lambda s: not s['rows'], 'closed')
                click(icon)
                click(state(lambda s: 'quit' in s['rows'], 'menu again')['rows']['quit'])
                rows = state(lambda s: 'stop' in s['rows'], 'question')['rows']
                assert set(rows) == {'cancel', 'stop'} and not (root / 'calls').exists(), rows
                shot('question')
                click(rows[answer])
            state(lambda s: not s['icon'], 'gone once stopped')
            assert (root / 'calls').read_text() == 'stop docker.service docker.socket\n'
        finally:
            for process in processes:
                process.terminate()
    errors = [line for line in (OUT / 'shell.log').read_text().splitlines()
              if any(part in line for part in ('BackgroundApp', 'SystemTray')) and ('Error' in line or 'WARN' in line)]
    assert not errors, errors
    print('PASS background applications in the tray')


if __name__ == '__main__':
    main()
