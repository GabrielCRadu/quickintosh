"""Closed glass stops the copying of animated wallpaper pictures, and opens again with the current one."""
import fcntl, json, os, shutil, signal, struct, subprocess, tempfile, threading, time, unittest
from pathlib import Path

SHELL = Path(os.environ['QUICKINTOSH_TEST_SOURCE'])
RUNTIME = os.environ['QUICKINTOSH_TEST_PRIVATE_RUNTIME']
WIDTH, HEIGHT = 1920, 1080
QML = '''import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.components.glass
ShellRoot{
 PanelWindow{id:panel;anchors{bottom:true;left:true;right:true}implicitHeight:138;exclusionMode:ExclusionMode.Ignore;WlrLayershell.layer:WlrLayer.Top;color:"transparent"
  property bool glass:false
  property int frames:0
  Item{id:host;anchors.fill:parent
   LiquidGlassBackdrop{id:back;wallpaperPath:GlassWallpaper.path;screenSize:Qt.size(panel.screen.width,panel.screen.height);windowPosition:Qt.point(0,panel.screen.height-138);monitorName:panel.screen.name;element:"dock";captureWindows:false;instantReveal:true;ready:panel.glass}
   Rectangle{anchors.centerIn:parent;width:580;height:66;radius:24;color:"#08000000"
    TahoeGlass{anchors.fill:parent;visible:panel.glass;backdrop:panel.glass ? back:null;cornerRadius:24}}
   Connections{target:host.Window.window;ignoreUnknownSignals:true;function onFrameSwapped(){panel.frames++}}
  }
 }
 IpcHandler{target:"qa";function glass(v:bool):void{panel.glass=v}function frames():string{return String(panel.frames)}}
}'''


class Engine:
    """Stands in for the wallpaper engine: 30 pictures a second on demand, otherwise one."""
    def __init__(self, folder, output):
        folder.mkdir(exist_ok=True)
        self.size = WIDTH * HEIGHT * 4
        self.demand = folder / (output + '.demand')
        self.demand.write_text('')
        self.box = open(folder / (output + '.lwfm'), 'w+b', buffering=0)
        self.box.truncate(64 + 3 * self.size)
        self.box.write(struct.pack('<4s5IQ', b'LWFM', 1, WIDTH, HEIGHT, WIDTH * 4, 3, 0))
        self.probe = open(self.demand, 'r+')
        self.color = (40, 90, 200)
        self.ended = threading.Event()
        self.thread = threading.Thread(target=self.draw, daemon=True)
        self.thread.start()

    def close(self):
        self.ended.set()
        self.thread.join()
        self.box.close()
        self.probe.close()

    def wanted(self):
        try:
            fcntl.flock(self.probe, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return True
        fcntl.flock(self.probe, fcntl.LOCK_UN)
        return False

    def draw(self):
        number, last = 0, 0
        while not self.ended.wait(1 / 30):
            if self.wanted() or time.monotonic() - last > 1:
                number += 1
                last = time.monotonic()
                red, green, blue = self.color
                picture = bytes([blue, green, red, 255]) * (WIDTH * HEIGHT)
                os.pwrite(self.box.fileno(), picture, 64 + number % 3 * self.size)
                os.pwrite(self.box.fileno(), struct.pack('<Q', number), 24)


class ClosedGlass(unittest.TestCase):
    def setUp(self):
        self.environment = dict(os.environ, XDG_RUNTIME_DIR=RUNTIME,
                                WAYLAND_DISPLAY=os.environ['QUICKINTOSH_TEST_PRIVATE_WAYLAND'],
                                HYPRLAND_INSTANCE_SIGNATURE=os.environ['QUICKINTOSH_TEST_PRIVATE_HYPRLAND'])
        output = json.loads(self.call('hyprctl', 'monitors', '-j'))[0]['name']
        directory = tempfile.TemporaryDirectory(prefix='qi-closed-')
        self.addCleanup(directory.cleanup)
        home = Path(directory.name) / 'home'
        self.root = Path(directory.name) / 'shell'
        self.root.mkdir()
        for item in SHELL.iterdir():
            if item.name != 'shell.qml':
                (self.root / item.name).symlink_to(item)
        (self.root / 'shell.qml').write_text(QML)
        project = Path(directory.name) / 'project'
        project.mkdir()
        still = str(next((SHELL / 'assets/wallpapers').glob('*.jpg')))
        engine = dict(path=str(project), renderer='scene', id='1', name='x', assets='', preview=still, error='', base='', dependency='')
        (home / '.config/quickintosh').mkdir(parents=True)
        (home / '.config/quickintosh/shell-config.json').write_text(json.dumps({'wallpaper': {
            'videoEnabled': True, 'path': still,
            'perDisplay': {output: {'path': still, 'videoPath': '', 'pathDark': '', 'pathLight': '', 'engine': {'path': engine}}}}}))
        self.engine = Engine(Path(RUNTIME) / 'quickintosh-engine', output)
        self.addCleanup(self.engine.close)
        self.environment.update(HOME=str(home), XDG_CONFIG_HOME=str(home / '.config'), XDG_CACHE_HOME=str(home / 'cache'),
                                XDG_STATE_HOME=str(home / 'state'), DBUS_SESSION_BUS_ADDRESS='unix:path=/nonexistent', QT_QPA_PLATFORM='wayland')
        self.environment.pop('QT_QPA_PLATFORMTHEME', None)
        with open('/out/shell.log', 'w') as log:
            self.shell = subprocess.Popen([os.environ['QUICKINTOSH_TEST_QS'], '-p', str(self.root)], env=self.environment,
                                          stdout=log, stderr=log, start_new_session=True)
        self.addCleanup(self.shell.wait)
        self.addCleanup(os.killpg, self.shell.pid, signal.SIGTERM)
        self.until(lambda: self.ipc('frames').isdigit(), 20, 'the shell did not start')
        time.sleep(2)

    def call(self, *command):
        return subprocess.run(command, env=self.environment, text=True, capture_output=True).stdout.strip()

    def ipc(self, *arguments):
        return self.call(os.environ['QUICKINTOSH_TEST_QS'], '-p', str(self.root), 'ipc', 'call', 'qa', *arguments)

    def until(self, condition, seconds, message):
        end = time.monotonic() + seconds
        while not condition():
            self.assertLess(time.monotonic(), end, message)
            time.sleep(.05)

    def asked(self):
        # The engine's own check can hold the lock for an instant.
        return sum((self.engine.wanted(), time.sleep(.01))[0] for _ in range(10)) > 5

    def work(self, seconds=3):
        def now():
            read = int(Path(f'/proc/{self.shell.pid}/io').read_text().split()[1])
            return read, int(self.ipc('frames')), time.monotonic()
        before = now()
        time.sleep(seconds)
        after = now()
        elapsed = after[2] - before[2]
        result = (after[0] - before[0]) / elapsed / 1e6, (after[1] - before[1]) / elapsed
        print('MB/s %.1f, window frames/s %.1f' % result, flush=True)
        return result

    def color(self):
        # The middle of the glass, blurred over one flat wallpaper color.
        picture = subprocess.run(['grim', '-g', f'{WIDTH // 2 - 8},{HEIGHT - 77} 16x16', '-t', 'ppm', '-'],
                                 env=self.environment, capture_output=True).stdout
        self.assertGreater(len(picture), 768, 'no screenshot')
        pixels = picture[-768:]
        return [sum(pixels[channel::3]) / 256 for channel in range(3)]

    def test_closed_glass_lets_go_and_opens_with_the_current_picture(self):
        self.assertFalse(self.asked(), 'glass that never opened asks for pictures')
        for opening in range(2):
            self.ipc('glass', 'true')
            self.until(self.asked, 3, 'open glass does not ask for pictures')
            self.assertGreater(self.work()[1], 20, 'open glass does not move with the wallpaper')
            self.ipc('glass', 'false')
            time.sleep(2)
            self.assertFalse(self.asked(), 'closed glass still asks for pictures')
            read, frames = self.work()
            self.assertLess(read, 2, 'closed glass still reads pictures')
            self.assertLess(frames, 2, 'closed glass still redraws its window')
        # The wallpaper changes while closed. The first look shows the new one.
        self.ipc('glass', 'true')
        time.sleep(1)
        blue = self.color()
        self.ipc('glass', 'false')
        self.engine.color = (210, 90, 40)
        time.sleep(3)
        self.ipc('glass', 'true')
        early = self.color()
        time.sleep(1)
        settled = self.color()
        print('before', blue, 'first', early, 'settled', settled, flush=True)
        self.assertGreater(abs(settled[0] - blue[0]), 20, 'the glass does not show the wallpaper')
        for first, final in zip(early, settled):
            self.assertAlmostEqual(first, final, delta=3, msg='reopened glass starts with a wrong picture')


if __name__ == '__main__':
    unittest.main()
