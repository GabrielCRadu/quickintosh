"""Automatic title bars follow what each window asks for: one frame per window, never two.

Hyprland answers "the server draws it" to every request, so only the request itself tells
which windows draw their own title bar. Real clients in a private Hyprland, without the shell.
"""
import json
import os
from pathlib import Path
import subprocess
import sys
import time

assert all(Path(os.environ[k]).resolve().is_relative_to('/tmp') for k in ('HOME', 'XDG_RUNTIME_DIR'))
OUT = Path(os.environ['QUICKINTOSH_REVIEW_DIR'])
OUT.mkdir(parents=True, exist_ok=True)
# GTK speaks KDE's older protocol: a header bar asks for no frame, a plain window for one.
GTK = '''import sys, gi
gi.require_version("Gtk", "4.0")
from gi.repository import GLib, Gtk
GLib.set_prgname(sys.argv[1])
def show(app):
    window = Gtk.ApplicationWindow(application=app, title=app.get_application_id(), default_width=500, default_height=300)
    if "header" in app.get_application_id():
        window.set_titlebar(Gtk.HeaderBar())
    window.present()
app = Gtk.Application(application_id=sys.argv[1], flags=1 << 5)
app.connect("activate", show)
app.run([])
'''
CLIENTS = {
    # name: (command, whether it needs a title bar)
    'qi.server': (['foot', '-o', 'csd.preferred=server', '-a', 'qi.server', 'sleep', '600'], True),
    'qi.client': (['foot', '-o', 'csd.preferred=client', '-a', 'qi.client', 'sleep', '600'], False),
    'qi.gtk.plain': ([sys.executable, '-c', GTK, 'qi.gtk.plain'], True),
    'qi.gtk.header': ([sys.executable, '-c', GTK, 'qi.gtk.header'], False),
    # Draws its own frame and never says so.
    'weston': (['weston-terminal', '--shell=/bin/cat'], False),
}


def ctl(*args):
    return subprocess.run(['hyprctl', *args], capture_output=True, text=True, timeout=8, check=True).stdout.strip()


def classes():
    return [c['class'] for c in json.loads(ctl('-j', 'clients')) if c['mapped']]


def main():
    processes = []
    env = dict(os.environ, GDK_BACKEND='wayland', GSK_RENDERER='cairo', GSETTINGS_BACKEND='memory')
    env.pop('GTK_CSD', None)
    try:
        with (OUT / 'clients.log').open('w') as log:
            for name, (command, _) in CLIENTS.items():
                processes.append(subprocess.Popen(command, stdout=log, stderr=log, env=env))
            until = time.monotonic() + 20
            while missing := [name for name in CLIENTS if not any(name in c for c in classes())]:
                assert time.monotonic() < until, (missing, classes(), (OUT / 'clients.log').read_text())
                time.sleep(.1)
        time.sleep(1)
        subprocess.run(['grim', str(OUT / 'frames.png')], check=True, timeout=10)
        assert ctl('quickintosh:terminal').startswith('ok '), 'the plugin is loaded'
        barred = ctl('quickintosh:titlebars', 'automatic').splitlines()
        found = {name: any(name in c for c in barred) for name in CLIENTS}
        assert found == {name: wanted for name, (_, wanted) in CLIENTS.items()}, (found, classes())
    finally:
        for process in processes:
            process.terminate()
    print('PASS one title bar for each window')


if __name__ == '__main__':
    main()
