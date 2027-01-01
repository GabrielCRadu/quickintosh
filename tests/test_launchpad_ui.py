"""The full-screen Launchpad with the real Dock, drawn and used on a private 1920x1080 compositor.

Checks the places of its parts on the screen, pages, search, folders, dragging, deleting,
what it saves, what it leaves behind when it closes, and that every way to Launchpad opens it.
"""
from pathlib import Path
import argparse, json, os, re, subprocess, tempfile, time

REPO = Path(__file__).resolve().parents[1]
APPS = [('App Store', 'appstore', ''), ('Safari', 'safari', 'Network'), ('Mail', 'internet-mail', 'Network'), ('Contacts', 'x-office-address-book', 'Office'),
        ('Calendar', 'calendar', 'Office'), ('Reminders', 'reminders', 'Office'), ('Notes', 'notes', 'Office'), ('Music', 'music', 'Audio'),
        ('Podcasts', 'podcasts', 'Audio'), ('TV', 'tv', 'Video'), ('Photos', 'photos', 'Graphics'), ('Camera', 'accessories-camera', 'Graphics'),
        ('Maps', 'maps', 'Network'), ('Weather', 'weather', 'Utility'), ('Clock', 'clock', 'Utility'), ('Calculator', 'accessories-calculator', 'Utility'),
        ('Firefox', 'firefox', 'Network'), ('Google Chrome', 'google-chrome', 'Network'), ('Discord', 'discord', 'Network'), ('Spotify', 'spotify', 'Audio'),
        ('Steam', 'steam', 'Game'), ('Blender', 'blender', 'Graphics'), ('GIMP', 'gimp', 'Graphics'), ('Inkscape', 'inkscape', 'Graphics'),
        ('Krita', 'krita', 'Graphics'), ('GarageBand', 'audacity', 'Audio'), ('OBS Studio', 'obs', 'Video'), ('VLC', 'vlc', 'Video'),
        ('Terminal', 'terminal', 'System'), ('Visual Studio Code', 'visual-studio-code', 'Development'), ('GitHub Desktop', 'github-desktop', 'Development'),
        ('Android Studio', 'android-studio', 'Development'), ('LibreOffice Calc', 'libreoffice-calc', 'Office'), ('LibreOffice Writer', 'libreoffice-writer', 'Office'),
        ('LibreOffice Impress', 'libreoffice-impress', 'Office'), ('Telegram', 'telegram', 'Network'), ('WhatsApp', 'whatsapp', 'Network'), ('Slack', 'slack', 'Network'),
        ('Zoom', 'zoom', 'Network'), ('Thunderbird', 'thunderbird', 'Network'), ('System Settings', 'preferences-system', 'System'),
        ('Creative Cloud Desktop App', 'affinity-designer', 'Graphics')]

SHELL = '''//@ pragma UseQApplication
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import qs.services
import qs.launchpad
import qs.ui.dock
ShellRoot {
 id: qa
 PanelWindow {
  anchors { top: true; bottom: true; left: true; right: true }
  WlrLayershell.layer: WlrLayer.Background
  exclusionMode: ExclusionMode.Ignore
  Image { anchors.fill: parent; source: "file://" + WallpaperSettings.pictureFor(""); fillMode: Image.PreserveAspectCrop }
 }
 PanelWindow { anchors { top: true; left: true; right: true } color: "#c0ff00ff"; implicitHeight: 32; exclusiveZone: 32 }
 FloatingWindow { title: "Application"; surfaceFormat.opaque: true; color: "#00ff00"; implicitWidth: 700; implicitHeight: 400 }
 Dock {}
 Launchpad { id: launchpad }
 property int spotlight: 0
 Connections { target: LauncherState; function onRequested() { ++qa.spotlight } }
 property var settings: null
 Component { id: settingsComponent; ReviewSettings {} }
 function walk(item, visit) { if (!item) return; visit(item); for (const child of item.children || []) walk(child, visit) }
 IpcHandler {
  target: "qa"
  function style(value: string): void { ShellConfig.options.launchpad.style = value }
  function reset(): void { ++ShellConfig.options.launchpad.resets }
  function launchpad(): int { const start = Date.now(); LauncherState.openApplications(); return Date.now() - start }
  function dock(edge: string, hides: bool, size: int): void {
   ShellConfig.options.dockAppearance.position = edge
   ShellConfig.options.dockAppearance.hoverToReveal = hides
   ShellConfig.options.dockAppearance.iconSize = size
  }
  function wallpaper(path: string): void { WallpaperSettings.apply("", "desktop", {path: path, video: false}) }
  function look(mode: string): void { ShellConfig.options.appearance.mode = mode }
  function still(value: bool): void { SettingsPreferences.accessibility.reduceMotion = value }
  function plain(value: bool): void { SettingsPreferences.accessibility.reduceTransparency = value }
  function lock(value: bool): void { SettingsPreferences.locked = value }
  function language(value: string): void { ShellConfig.options.general.language = value }
  function settings(): void {
   qa.settings = settingsComponent.createObject(null)
   qa.settings.visible = true
  }
  function row(): bool {
   let found = false
   walk(qa.settings?.contentItem ?? null, item => { if (item.objectName === "launchpad-style") found = true })
   if (found) qa.settings.choose({id: "desktop", term: "Launchpad style"}, false)
   else qa.settings.navigate("desktop")
   return found
  }
  function choose(index: int): void { walk(qa.settings.contentItem, item => { if (item.objectName === "launchpad-style") item.picked(index) }) }
  function chosen(): string { return ShellConfig.options.launchpad.style }
  function state(): string {
   const items = {}, win = launchpad.qaWindow
   let page = null
   walk(win?.contentItem ?? null, item => {
    if (!String(item.objectName).startsWith("launchpad") || !item.visible) return
    if (item.objectName === "launchpad") page = item
    const at = item.mapToItem(null, 0, 0), end = item.mapToItem(null, item.width, item.height)
    items[item.objectName] = {x: at.x, y: at.y, width: end.x - at.x, height: end.y - at.y, name: item.name ?? "", text: item.text ?? "", selected: item.selected === true}
   })
   return JSON.stringify({ready: !!LaunchpadState.pages && ShellConfig.ready, opened: LaunchpadState.opened, presented: LaunchpadState.presented, window: !!win, dock: LaunchpadState.dockExtent, folderOpen: LaunchpadState.folderOpen,
    raised: LaunchpadState.raiseDock, output: LaunchpadState.output, screen: win?.screen?.name ?? "", apps: DesktopEntries.applications.values.length, spotlight: qa.spotlight, items, pages: LaunchpadState.pages, fresh: LaunchpadState.fresh,
    page: page ? {settled: page.arrival === 1 && (page.unfold === 0 || page.unfold === 1), opacity: page.opacity, slide: page.pager.slide, number: page.pager.page, count: page.pager.count, selected: page.selected,
     jiggles: page.jiggles, removable: Object.keys(page.removable), doomed: page.doomed, metrics: page.m, panel: page.panel, listed: page.listed, focus: page.Window.activeFocusItem?.objectName ?? ""} : null})
  }
 }
}
'''


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    for name in ('source', 'bundle', 'environment', 'output'):
        parser.add_argument('--' + name, type=Path, required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, **json.loads(args.environment.read_text()))
    assert env['XDG_RUNTIME_DIR'].startswith('/tmp/qi-i-')
    with tempfile.TemporaryDirectory(prefix='qi-launchpad-') as home:
        root, app = Path(home), Path(home)/'app'
        app.mkdir()
        for item in args.source.iterdir():
            if item.name not in ('shell.qml', 'launchpad'):
                (app/item.name).symlink_to(item)
        (app/'launchpad').mkdir()
        for item in (args.source/'launchpad').iterdir():
            (app/'launchpad'/item.name).write_text(item.read_text())
        window = app/'launchpad/Launchpad.qml'
        text = window.read_text()
        assert text.count('            id: win\n') == 1
        window.write_text(text.replace('    id: root\n', '    id: root\n    property var qaWindow: null\n', 1)
                          .replace('            id: win\n', '            id: win\n            Component.onCompleted: root.qaWindow = win\n            Component.onDestruction: root.qaWindow = null\n'))
        (app/'shell.qml').write_text(SHELL)
        (app/'ReviewSettings.qml').write_text((args.source/'settings.qml').read_text())
        registry = (app/'qmldir').read_text()
        (app/'qmldir').unlink()
        (app/'qmldir').write_text(registry + '\nReviewSettings ReviewSettings.qml\n')
        folder = root/'.local/share/applications'
        folder.mkdir(parents=True)
        # The icons of the desktop without its applications.
        (root/'share').mkdir()
        (root/'share/icons').symlink_to(args.bundle/'runtime/share/icons')

        def install(name, icon, kind):
            key = 'org.test.' + re.sub(r'\W', '', name)
            (folder/f'{key}.desktop').write_text(f'[Desktop Entry]\nType=Application\nName={name}\nIcon={icon}\nCategories={kind};\nExec=touch {home}/{key}\n')
            return key

        keys = {name: install(name, icon, kind) for name, icon, kind in APPS}
        ordered = [keys[name] for name in sorted(keys, key=str.lower)]
        config = root/'.config/quickintosh'
        (config/'core').mkdir(parents=True)
        pictures = args.source/'assets/wallpapers'
        (config/'shell-config.json').write_text(json.dumps({'wallpaper': {'path': str(pictures/'daniel-leone.jpg')}, 'appearance': {'mode': 'dark'}, 'general': {'language': 'en'},
                                                            'dockAppearance': {'hoverToReveal': False, 'iconSize': 54}}))
        env.update(HOME=home, XDG_CONFIG_HOME=home+'/.config', XDG_CACHE_HOME=home+'/cache', XDG_STATE_HOME=home+'/state', XDG_DATA_HOME=home+'/.local/share',
                   XDG_DATA_DIRS=home+'/share', DBUS_SESSION_BUS_ADDRESS='unix:path=/nonexistent', DBUS_SYSTEM_BUS_ADDRESS='unix:path=/nonexistent')
        env.pop('DISPLAY', None)
        qs, log = env['QUICKINTOSH_TEST_QS'], args.output/'qml.log'
        saved = config/'core/launchpad.json'

        def ipc(*words):
            return subprocess.check_output([qs, '-p', str(app), 'ipc', 'call', 'qa', *map(str, words)], env=env, text=True, stderr=subprocess.DEVNULL, timeout=8)

        def state():
            return json.loads(ipc('state'))

        def hyprctl(*words):
            return subprocess.check_output(['hyprctl', *words], env=env, text=True, timeout=5)

        def wait(predicate, what, seconds=12):
            deadline, last = time.monotonic() + seconds, None
            while time.monotonic() < deadline:
                assert shell.poll() is None, log.read_text()[-3000:]
                try:
                    last = state()
                    if predicate(last):
                        return last
                except (ValueError, KeyError, TypeError, IndexError, subprocess.SubprocessError) as error:
                    last = last or repr(error)
                time.sleep(.05)
            raise AssertionError((what, {k: v for k, v in last.items() if k != 'items'} if isinstance(last, dict) else last))

        def layers():
            found = {}
            for levels in json.loads(hyprctl('-j', 'layers')).values():
                for level, rows in levels['levels'].items():
                    for row in rows:
                        found.setdefault(row['namespace'], []).append(int(level))
            return found

        pointer = None

        def send(command):
            pointer.stdin.write(command + '\n')
            pointer.stdin.flush()
            assert pointer.stdout.readline().strip() == 'ok', command

        def at(x, y):
            send(f'at {round(x)} {round(y)}')

        def click(x, y):
            at(x, y)
            time.sleep(.05)
            send('down')
            time.sleep(.05)
            send('up')

        def centre(key, now=None):
            item = (now or state())['items']['launchpad-tile-' + key]
            return item['x'], item['y']

        def press(*names):
            subprocess.run(['wtype', *(part for name in names for part in ('-k', name))], env=env, check=True, timeout=10)

        def write(text):
            subprocess.run(['wtype', '-d', '15', text], env=env, check=True, timeout=10)

        def shot(name, *options):
            subprocess.run(['grim', *options, str(args.output/f'{name}.png')], env=env, check=True, stderr=subprocess.DEVNULL, timeout=10)

        def pixel(x, y):
            data = subprocess.check_output(['grim', '-t', 'ppm', '-g', f'{round(x)},{round(y)} 1x1', '-'], env=env, timeout=10)
            return tuple(data[-3:])

        def drag(start, *stops, drop=True):
            at(*start)
            time.sleep(.05)
            send('down')
            time.sleep(.05)
            here = start
            for x, y, rest in stops:
                for step in range(1, 9):
                    at(here[0] + (x - here[0])*step/8, here[1] + (y - here[1])*step/8)
                    time.sleep(.012)
                here = (x, y)
                time.sleep(rest)
            if drop:
                send('up')

        built = []

        def open_it():
            built.append(int(ipc('launchpad')))
            return wait(lambda s: s['opened'] and s['page']['settled'] and s['raised'], 'open')

        def close_it():
            ipc('launchpad')
            return wait(lambda s: not s['window'], 'closed')

        def near(value, expected, slack, what):
            assert abs(value - expected) <= slack, (what, value, expected)

        with log.open('w') as stream:
            shell = subprocess.Popen([qs, '-p', str(app)], env=env, stdout=stream, stderr=stream)
        try:
            wait(lambda s: s['ready'] and s['apps'] == len(APPS) and s['dock'] > 0, 'start')
            pointer = subprocess.Popen([os.environ['QI_PRIVATE_POINTER']], env=env, stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True)
            hyprctl('dismissnotify')
            time.sleep(1)
            shot('desktop')

            # Spotlight's Launchpad is what one gets without choosing. Nothing of this one exists then, or while it is closed.
            ipc('launchpad')
            now = wait(lambda s: s['spotlight'] == 1, 'Spotlight by default')
            assert not now['opened'] and not now['window'] and not saved.exists()
            ipc('style', 'classic')
            time.sleep(.3)
            assert 'quickintosh:launchpad' not in layers()

            # The first time: every application by name, 35 to a page, none of them marked as new.
            now = open_it()
            assert now['spotlight'] == 1
            assert [key for page in now['pages'] for key in page] == ordered, now['pages']
            assert [len(page) for page in now['pages']] == [35, 7] and now['fresh'] == []
            assert json.loads(saved.read_text())['pages'] == now['pages']
            time.sleep(.8)
            shot('grid')
            now = state()
            m = now['page']['metrics']
            first, second, below = (centre(key, now) for key in (ordered[0], ordered[1], ordered[7]))
            near(second[0] - first[0], 215, 6, 'column'); near(below[1] - first[1], 174, 8, 'row'); near(first[1], 135.5, 6, 'first icon')
            near(m['icon'], 122, 6, 'icon')
            field, dots = now['items']['launchpad-search'], now['items']['launchpad-dots']
            near(now['items']['launchpad-dots']['x'] + dots['width']/2, 960, 1, 'dots')
            near(1080 - now['dock'] - (dots['y'] + dots['height']/2), 46, 3, 'dots above the Dock')
            assert now['page']['focus'] == 'launchpad-search'
            shown = layers()
            assert shown['quickintosh:launchpad'] == [3] and shown['quickshell:dock'] == [3], shown
            # Neither the window nor the menu bar shows; the wallpaper does, out of focus.
            for x, y in ((960, 560), (400, 12), (1500, 12)):
                red, green, blue = pixel(x, y)
                assert not (green > 200 and red < 90) and not (red > 150 and blue > 150 and green < 90), (x, y, red, green, blue)

            # Pages: a dot, the keys, the wheel, a pointer that pulls the page.
            dot = now['items']['launchpad-dot-1']
            click(dot['x'] + 10, dot['y'] + 10)
            wait(lambda s: s['page']['slide'] == 1, 'dot')
            time.sleep(.3)
            shot('second-page')
            press('Prior')
            wait(lambda s: s['page']['slide'] == 0 and s['page']['selected'] == ordered[0], 'previous page')
            at(960, 500); send('wheel 0 15')
            wait(lambda s: s['page']['slide'] == 1, 'wheel')
            time.sleep(.3); send('wheel 0 -15')
            wait(lambda s: s['page']['slide'] == 0, 'wheel back')
            gap = (first[0] + second[0])/2
            drag((gap + 4*m['column'], 500), (gap + .7*m['column'], 500, 0))
            wait(lambda s: s['page']['slide'] == 1, 'pulled page')
            assert state()['opened']
            drag((gap, 900), (gap + 300, 900, .2), (gap, 900, .2))
            wait(lambda s: s['page']['slide'] == 1 and s['opened'], 'page that comes back')
            press('Prior')
            wait(lambda s: s['page']['slide'] == 0, 'first page')
            press('Right', 'Right', 'Down', 'Left')
            wait(lambda s: s['page']['selected'] == ordered[8], 'arrows')

            # Searching.
            write('ca')
            now = wait(lambda s: s['page']['listed'] == [keys[name] for name in ('Calculator', 'Calendar', 'Camera', 'LibreOffice Calc')], 'results')
            assert now['page']['selected'] == keys['Calculator'] and 'launchpad-dots' not in now['items']
            row = [now['items']['launchpad-result-' + key] for key in now['page']['listed']]
            near((row[0]['x'] + row[-1]['x'])/2, 960, 1, 'centred results')
            time.sleep(.3)
            shot('search')
            press('Right', 'BackSpace', 'BackSpace')
            now = wait(lambda s: len(s['page']['listed']) == 35, 'cleared search')
            write('gb')
            wait(lambda s: s['page']['listed'] == [keys['GarageBand']], 'initials')
            press('Escape')
            assert wait(lambda s: len(s['page']['listed']) == 35, 'Escape clears')['opened']

            # One application held over another makes a folder, named after them, that opens.
            now = state()
            drag(centre(keys['GIMP'], now), (*centre(keys['Blender'], now), .4), drop=False)
            shot('drag')
            send('up')
            now = wait(lambda s: s['folderOpen'] and s['page']['settled'] and s['page']['focus'] == 'launchpad-folder-name', 'new folder')
            group = next(item for page in now['pages'] for item in page if isinstance(item, dict))
            assert group['apps'] == [keys['Blender'], keys['GIMP']] and group['name'] == 'Graphics', group
            write('Art')
            press('Return')
            wait(lambda s: s['pages'][0][2].get('name') == 'Art' and s['page']['focus'] == 'launchpad-search', 'renamed folder')
            press('Escape')
            now = wait(lambda s: not s['folderOpen'] and s['page']['settled'] and s['page']['slide'] == 0 and 'launchpad-folder' not in s['items'], 'closed folder')
            for name in ('Inkscape', 'Krita', 'Firefox', 'Discord'):
                now = state()
                drag(centre(keys[name], now), (*centre('folder:1', now), .3))
                wait(lambda s: keys[name] in s['pages'][0][2]['apps'], name + ' into the folder')
                time.sleep(.45)
            shot('grid-with-folder')
            click(*centre('folder:1'))
            now = wait(lambda s: s['folderOpen'] and s['page']['settled'], 'folder')
            time.sleep(.3)
            shot('folder')
            panel, m = now['page']['panel'], now['page']['metrics']
            near(panel['width'], 7*m['column'] + 40, .1, 'panel'); near(panel['x'] + panel['width']/2, 960, 1, 'panel')
            near(panel['y'] + panel['height']/2, 540, 1, 'panel')
            assert 'launchpad-search' not in now['items'], 'the grid and its field leave'
            # The order inside, and out of the folder again.
            inside = now['items']
            a, b = inside['launchpad-inside-' + keys['Blender']], inside['launchpad-inside-' + keys['GIMP']]
            drag((a['x'], a['y']), (b['x'] + 20, b['y'], .5))
            wait(lambda s: s['pages'][0][2]['apps'][:2] == [keys['GIMP'], keys['Blender']], 'order in the folder')
            time.sleep(.45)
            now = state()
            b = now['items']['launchpad-inside-' + keys['Firefox']]
            target = (m['left'] + m['column']*6.97, m['top'] + m['row']*4.5)
            drag((b['x'], b['y']), (*target, .9))
            now = wait(lambda s: not s['folderOpen'] and keys['Firefox'] not in s['pages'][0][2]['apps'] and keys['Firefox'] in s['pages'][0], 'out of the folder')

            # Another order, kept in the file; and onto the next page by waiting at the edge.
            time.sleep(.5)
            now = state()
            keep = now['page']['listed']
            x, y = centre(keep[9], now)
            drag(centre(keep[0], now), (x - m['column']*.45, y, .5))
            now = wait(lambda s: s['pages'][0][9] == keep[0] and s['pages'][0][0] == keep[1], 'moved')
            assert json.loads(saved.read_text())['pages'] == now['pages']
            time.sleep(.45)
            drag(centre(keep[0]), (1900, 500, 1.3), (m['left'] + m['column']*.5, m['top'] + m['row']*4.5, .5))
            now = wait(lambda s: s['pages'][1][-1] == keep[0] and s['page']['slide'] == 1, 'next page')
            time.sleep(.45)
            # A drag that is given up changes nothing.
            before = state()['pages']
            drag(centre(keep[0]), (800, 300, .4), drop=False)
            press('Escape')
            send('up')
            time.sleep(.3)
            now = state()
            assert now['pages'] == before and now['opened'], 'a cancelled drag'
            press('Prior')

            # A long press: everything wobbles, and what may be deleted has a badge. Deleting asks first.
            wait(lambda s: s['page']['slide'] == 0, 'first page')
            at(*centre(keys['Mail'])); send('down'); time.sleep(.9); send('up')
            now = wait(lambda s: s['page']['jiggles'], 'long press')
            assert now['opened']
            # These are launchers in the folder of the user, which the Island can remove too.
            wait(lambda s: keys['Calendar'] in s['page']['removable'], 'what can be deleted')
            time.sleep(.3)
            shot('jiggle')
            x, y = centre(keys['Calendar'])

            def badge():
                click(x - m['icon']*.4, y - m['icon']*.4)
            badge()
            now = wait(lambda s: s['page']['doomed'] == keys['Calendar'] and 'launchpad-delete' in s['items'], 'question')
            time.sleep(.3)
            shot('delete')
            press('Escape')
            wait(lambda s: not s['page']['doomed'] and s['page']['jiggles'], 'no deletion')
            assert (folder/f"{keys['Calendar']}.desktop").exists()
            badge()
            now = wait(lambda s: s['items'].get('launchpad-delete-confirm', {}).get('width'), 'the question again')
            button = now['items']['launchpad-delete-confirm']
            click(button['x'] + button['width']/2, button['y'] + button['height']/2)
            now = wait(lambda s: s['apps'] == len(APPS) - 1 and keys['Calendar'] not in s['page']['listed'], 'deleted')
            assert not (folder/f"{keys['Calendar']}.desktop").exists()
            press('Escape')
            now = wait(lambda s: not s['page']['jiggles'] and s['opened'], 'calm again')

            # The same for as long as Alt is held.
            held = subprocess.Popen(['wtype', '-P', 'Alt_L', '-s', '1200', '-p', 'Alt_L'], env=env)
            wait(lambda s: s['page']['jiggles'], 'Alt held')
            held.wait(timeout=5)
            wait(lambda s: not s['page']['jiggles'] and s['opened'], 'Alt let go')

            # An application starts and Launchpad leaves with its window and the raised Dock.
            click(*centre(keys['Maps']))
            wait(lambda s: not s['opened'] and not s['window'] and not s['raised'], 'launch')
            wait(lambda s: (root/keys['Maps']).exists(), 'launched')
            time.sleep(.3)
            shown = layers()
            assert 'quickintosh:launchpad' not in shown and shown['quickshell:dock'] == [2], shown
            assert json.loads(hyprctl('-j', 'activewindow')).get('title') == 'Application', 'the focus returns'

            # Applications that come and go while it is closed. The new one is marked until it is opened.
            (folder/f"{keys['Zoom']}.desktop").unlink()
            fresh = install('Brand New', 'kdenlive', 'Video')
            wait(lambda s: s['apps'] == len(APPS) - 1, 'installed')
            time.sleep(1)
            now = open_it()
            now = wait(lambda s: s['fresh'] == [fresh], 'new application')
            press('Next')
            now = wait(lambda s: s['page']['slide'] == 1, 'second page')
            assert now['page']['listed'][-1] == fresh and keys['Zoom'] not in now['page']['listed'], now['page']['listed']
            time.sleep(.2)
            shot('new-application')
            # It is installed again and has its old place.
            install('Zoom', 'zoom', 'Network')
            now = wait(lambda s: keys['Zoom'] in s['page']['listed'], 'installed again')
            assert now['page']['listed'][-1] == fresh
            press('Escape')
            wait(lambda s: not s['window'], 'Escape closes')

            # Empty space closes it; so do the lock, and a Dock that hides comes out and the picture follows a light wallpaper.
            ipc('dock', 'bottom', 'true', 54)
            ipc('wallpaper', pictures/'jonatan.jpg'); ipc('look', 'light')
            now = open_it()
            time.sleep(1)
            shot('grid-light')
            click(30, 500)
            wait(lambda s: not s['window'], 'empty space closes')
            open_it()
            ipc('lock', 'true')
            wait(lambda s: not s['window'], 'lock closes')
            ipc('launchpad')
            time.sleep(.3)
            assert not state()['opened'], 'it does not open over the lock'
            ipc('lock', 'false')

            # A Dock at the side takes its width; a click on its Launchpad icon, and on another one, closes this.
            ipc('dock', 'left', 'false', 54)
            time.sleep(.6)
            now = open_it()
            time.sleep(.5)
            shot('dock-left')
            near(now['page']['metrics']['centre'], (1920 + now['dock'])/2, 1, 'beside the Dock')
            assert min(item['x'] for name, item in now['items'].items() if name.startswith('launchpad-tile-')) - m['icon']/2 > now['dock']
            close_it()
            ipc('dock', 'bottom', 'false', 54)
            time.sleep(.6)

            # The Dock's own icon opens and closes it, and an icon of a running application leaves it for that one.
            # It tells where it is only while it hides by itself.
            ipc('dock', 'bottom', 'true', 54)
            time.sleep(.5)
            x, y = json.loads(subprocess.check_output([qs, '-p', str(app), 'ipc', 'call', 'dock', 'state'], env=env, text=True, timeout=8))['rectangle'][:2]
            ipc('dock', 'bottom', 'false', 54)
            time.sleep(.5)

            def dock_icon(index):
                click(x + 8 + 35 + 65*index, y + 39)
            dock_icon(0)
            wait(lambda s: s['opened'] and s['page']['settled'] and s['raised'], 'opened from the Dock')
            time.sleep(.3)
            dock_icon(0)
            wait(lambda s: not s['window'], 'closed from the Dock')
            open_it()
            dock_icon(5)
            wait(lambda s: not s['window'], 'another icon of the Dock')
            time.sleep(.4)
            assert json.loads(hyprctl('-j', 'activewindow')).get('title') == 'Application'

            # On a second screen with a fractional scale: on that one, with the sizes of a 1280x720 screen.
            hyprctl('output', 'create', 'headless', 'LP2')
            hyprctl('eval', 'hl.monitor({output="LP2",mode="1600x900@60",position="1920x0",scale=1.25})')
            hyprctl('dispatch', 'hl.dsp.focus({monitor="LP2"})')
            time.sleep(1.5)
            now = open_it()
            m = now['page']['metrics']
            assert now['output'] == now['screen'] == 'LP2' and (m['width'], m['height']) == (1280, 720), (now['output'], now['screen'], m)
            near(m['column'], 157, 1, 'column of 1280x720')
            time.sleep(.8)
            shot('second-screen', '-o', 'LP2')
            write('a')
            wait(lambda s: s['page']['listed'] and s['page']['listed'][0] == keys['Android Studio'], 'search on the second screen')
            press('Escape')
            hyprctl('output', 'remove', 'LP2')
            wait(lambda s: not s['window'], 'a screen that goes away')
            time.sleep(.5)

            # Without motion it is there at once, in the other languages too.
            ipc('still', 'true'); ipc('plain', 'true'); ipc('language', 'pt_BR')
            now = open_it()
            assert now['page']['opacity'] == 1
            time.sleep(.4)
            shot('reduced')
            click(*centre('folder:1'))
            wait(lambda s: s['folderOpen'] and s['page']['settled'], 'folder without motion')
            press('Escape')
            wait(lambda s: not s['folderOpen'] and 'launchpad-folder' not in s['items'], 'closed without motion')
            close_it()

            # The reset in Settings.
            ipc('reset')
            now = open_it()
            now = wait(lambda s: s['pages'] and not any(isinstance(item, dict) for page in s['pages'] for item in page), 'reset')
            assert now['pages'][0][0] == ordered[0] and now['fresh'] == []
            # Three quick presses end closed, as an odd number of them began open.
            for _ in range(3):
                ipc('launchpad')
            wait(lambda s: not s['window'] and not s['opened'], 'turned back half way')
            # The choice in Settings.
            ipc('still', 'false'); ipc('plain', 'false'); ipc('language', 'en'); ipc('look', 'dark')
            ipc('settings')
            wait(lambda s: ipc('row').strip() == 'true', 'the row in Settings', 30)
            time.sleep(1.5)
            shot('setting')
            ipc('choose', 0)
            assert ipc('chosen').strip() == 'spotlight'
            ipc('choose', 1)
            assert ipc('chosen').strip() == 'classic'
            ipc('choose', 0)
            ipc('launchpad')
            wait(lambda s: s['spotlight'] == 2 and not s['opened'], 'back to Spotlight')

            # The next session has the same order, although the reset was used in this one.
            ipc('style', 'classic')
            time.sleep(1.5)
            shell.terminate()
            shell.wait(timeout=10)
            assert json.loads((config/'shell-config.json').read_text())['launchpad'] == {'style': 'classic', 'resets': 1}
            order = json.loads(saved.read_text())
            order['pages'][0][:2] = [{'folder': 1, 'name': 'Mine', 'apps': order['pages'][0][:2]}]
            saved.write_text(json.dumps(order))
            with log.open('a') as stream:
                shell = subprocess.Popen([qs, '-p', str(app)], env=env, stdout=stream, stderr=stream)
            wait(lambda s: s['ready'] and s['apps'] and s['dock'] > 0, 'second start')
            time.sleep(1)
            now = open_it()
            assert now['pages'][0][0] == order['pages'][0][0], now['pages'][0][:2]
            assert json.loads(saved.read_text())['pages'] == order['pages']
        finally:
            if pointer:
                pointer.stdin.close()
                pointer.wait(timeout=5)
            shell.terminate()
            shell.wait(timeout=10)
        text = log.read_text()
        for problem in ('Failed to load configuration', 'ReferenceError', 'TypeError', 'Binding loop', 'Unable to assign', 'Cannot assign'):
            assert problem not in text, text[-3000:]
    print('Milliseconds to make the window, each time:', built)
    print('PASS full-screen Launchpad: places, pages, search, folders, dragging, deleting, saved order, Dock, lock, settings')


if __name__ == '__main__':
    main()
