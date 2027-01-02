"""Several MPRIS players on a private bus: `add|play|pause|remove NAME` on stdin; commands they receive on stdout."""
import os, sys, threading
from gi.repository import Gio, GLib

address = os.environ['DBUS_SESSION_BUS_ADDRESS']
assert address.startswith(('unix:path=/run/user/', 'unix:path=/tmp/qi-')) and os.environ.get('HYPRLAND_INSTANCE_SIGNATURE') == 'quickintosh-test', address
ROOT, PLAYER, OBJECT = 'org.mpris.MediaPlayer2', 'org.mpris.MediaPlayer2.Player', '/org/mpris/MediaPlayer2'
V = GLib.Variant
CAN = ('CanGoNext', 'CanGoPrevious', 'CanPlay', 'CanPause', 'CanSeek', 'CanControl')


def interface(name, properties, methods=()):
    return (f'<interface name="{name}">' + ''.join(f'<method name="{method}"/>' for method in methods)
            + ''.join(f'<property name="{key}" type="{value.get_type_string()}" access="read"/>' for key, value in properties.items()) + '</interface>')


class Player:
    def __init__(self, name):
        self.name, self.track, self.status = name, 0, 'Stopped'
        flags = Gio.DBusConnectionFlags.AUTHENTICATION_CLIENT | Gio.DBusConnectionFlags.MESSAGE_BUS_CONNECTION
        self.bus = Gio.DBusConnection.new_for_address_sync(address, flags, None, None)
        xml = '<node>' + interface(ROOT, self.root()) + interface(PLAYER, self.player(), ('Next', 'Previous', 'PlayPause', 'Play', 'Pause', 'Stop')) + '</node>'
        for info in Gio.DBusNodeInfo.new_for_xml(xml).interfaces:
            self.bus.register_object(OBJECT, info, self.call, lambda _bus, _from, _path, kind, key: (self.root() if kind == ROOT else self.player())[key], None)
        Gio.bus_own_name_on_connection(self.bus, f'{ROOT}.{name}', 0, None, None)

    def root(self):
        return {'Identity': V('s', self.name), 'DesktopEntry': V('s', self.name), 'SupportedUriSchemes': V('as', []), 'SupportedMimeTypes': V('as', []),
                **{key: V('b', False) for key in ('CanQuit', 'CanRaise', 'HasTrackList')}}

    def player(self):
        # As a browser does for live radio: one track id for every song, and no useful length.
        return {'PlaybackStatus': V('s', self.status), 'Position': V('x', 5_000_000), **{key: V('b', True) for key in CAN},
                **{key: V('d', 1) for key in ('Rate', 'MinimumRate', 'MaximumRate', 'Volume')},
                'Metadata': V('a{sv}', {'mpris:trackid': V('o', '/track/live'), 'mpris:length': V('x', 2**63 - 1),
                                        'xesam:title': V('s', f'{self.name} song {self.track}'), 'xesam:artist': V('as', [f'{self.name} station'])})}

    def set(self, status):
        self.status = status
        now = self.player()
        changed = {key: now[key] for key in ('PlaybackStatus', 'Metadata')}
        self.bus.emit_signal(None, OBJECT, 'org.freedesktop.DBus.Properties', 'PropertiesChanged', V('(sa{sv}as)', (PLAYER, changed, [])))

    def call(self, _bus, _from, _path, _interface, method, _arguments, invocation):
        print(self.name, method, flush=True)
        self.track += {'Next': 1, 'Previous': -1}.get(method, 0)
        self.set({'Play': 'Playing', 'Pause': 'Paused', 'Stop': 'Stopped', 'PlayPause': 'Paused' if self.status == 'Playing' else 'Playing'}.get(method, self.status))
        invocation.return_value(None)


players = {}


def command(line):
    action, name = line.split()
    if action == 'add':
        players[name] = Player(name)
    elif action == 'remove':
        players.pop(name).bus.close_sync()
    else:
        players[name].set('Playing' if action == 'play' else 'Paused')


def read():
    for line in sys.stdin:
        GLib.idle_add(command, line)
    GLib.idle_add(loop.quit)


loop = GLib.MainLoop()
threading.Thread(target=read, daemon=True).start()
loop.run()
