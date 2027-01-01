"""Check the built Arch bundle cannot launch an undecorated Nautilus process."""
from pathlib import Path
import os, re, shutil, subprocess, tempfile, unittest
import xml.etree.ElementTree as ET

BUNDLE = os.environ.get('QUICKINTOSH_TEST_BUNDLE')

@unittest.skipUnless(BUNDLE, 'Compiled Arch bundle required')
class FinderEntrypoints(unittest.TestCase):
    def test_direct_command_uses_finder_integration(self):
        runtime = Path(BUNDLE) / 'runtime'
        self.assertEqual((runtime / 'bin/nautilus').resolve(),
                         (runtime / 'bin/quickintosh-finder').resolve())
        wrapper = (runtime / 'bin/nautilus').read_text()
        for setting in ['LD_PRELOAD=', 'QUICKINTOSH_FINDER_CONTROL=', 'G_RESOURCE_OVERLAYS=']:
            self.assertIn(setting, wrapper)
        self.assertIn('/bin:', wrapper)  # private Nautilus dependency precedes public alias

    def test_chooser_theme_matches_the_native_window_class(self):
        with tempfile.TemporaryDirectory() as home:
            env = dict(HOME=home, PATH=os.environ['PATH'], XDG_CONFIG_HOME=home+'/.config',
                       XDG_RUNTIME_DIR=home, DBUS_SESSION_BUS_ADDRESS='unix:path=/nonexistent',
                       GSETTINGS_BACKEND='memory')
            subprocess.run([Path(BUNDLE)/'runtime/bin/quickintosh-desktop-profile', 'enter'],
                           env=env, check=True, timeout=40)
            for name in ('gtk.css', 'quickintosh-live.css'):
                css = (Path(home)/'.config/gtk-4.0'/name).read_text()
                for selector in ('.qi-picture', '.qi-capsule', '.qi-folder-name'):
                    self.assertIn('window.nautilus-file-chooser '+selector, css)

    @unittest.skipUnless(shutil.which('gresource'), 'GLib resource inspector required')
    def test_chooser_header_is_outside_sidebar_overlay(self):
        wrapper = (Path(BUNDLE)/'runtime/bin/quickintosh-finder').read_text()
        binary = Path(re.search(r'/nix/store/[a-z0-9]+-nautilus-[0-9.]+/bin', wrapper)[0])/'.nautilus-wrapped'

        def resource(name):
            return subprocess.check_output(['gresource', 'extract', binary,
                f'/org/gnome/nautilus/ui/nautilus-{name}.ui'], text=True)

        chooser = resource('file-chooser')
        root = ET.fromstring(chooser)
        header = root.find(".//object[@class='AdwToolbarView']/child[@type='top']/object[@id='toolbar']/../..")
        self.assertIsNotNone(header)
        self.assertIsNotNone(header.find("property[@name='content']/object[@id='split_view']"))
        self.assertEqual(len(root.findall(".//object[@class='NautilusToolbar']")), 1)
        narrow = root.find(".//object[@class='AdwLayout']/property[.='narrow']/..")
        action = narrow.find("./property[@name='content']/object[@class='GtkBox']/child/object/property[.='accept-button']")
        self.assertIsNotNone(action, 'Keep long portal labels on a separate row')
        self.assertNotIn('sidebar-show-symbolic', chooser)
        for icon in ['filter', 'folder-plus', 'pencil', 'arrow-back-up']:
            self.assertIn('/' + icon + '.png', chooser)
        assets = Path(re.search(r'/nix/store/[a-z0-9]+-quickintosh-finder-png/', chooser)[0])
        for icon in ('search', 'view_sidebar', 'grid', 'list', 'dots', 'filter-2', 'filter',
                     'folder-plus', 'pencil', 'arrow-back-up', 'plus', 'minus'):
            self.assertEqual((assets / (icon + '.png')).read_bytes()[:8], b'\x89PNG\r\n\x1a\n')
        self.assertNotIn('slot.search-global', chooser)
        self.assertIn('slot.search-global', resource('view-controls'))
        self.assertIn('slot.search-visible', resource('toolbar'))

    def test_dbus_activation_uses_same_wrapper(self):
        runtime = Path(BUNDLE) / 'runtime'
        for name in ('org.gnome.Nautilus', 'org.freedesktop.FileManager1'):
            service = (runtime / 'share/dbus-1/services' / (name + '.service')).read_text()
            self.assertIn('Name=' + name, service)
            executable = next(line[5:].split()[0] for line in service.splitlines() if line.startswith('Exec='))
            self.assertEqual(Path(executable).resolve(), (runtime / 'bin/quickintosh-finder').resolve())
            self.assertIn('--gapplication-service', service)

if __name__ == '__main__':
    unittest.main()
