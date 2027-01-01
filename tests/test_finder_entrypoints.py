"""Check the built Arch bundle cannot launch an undecorated Nautilus process."""
from pathlib import Path
import os, subprocess, tempfile, unittest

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

    def test_dbus_activation_uses_same_wrapper(self):
        runtime = Path(BUNDLE) / 'runtime'
        service = (runtime / 'share/dbus-1/services/org.gnome.Nautilus.service').read_text()
        executable = next(line[5:].split()[0] for line in service.splitlines() if line.startswith('Exec='))
        self.assertEqual(Path(executable).resolve(), (runtime / 'bin/quickintosh-finder').resolve())
        self.assertIn('--gapplication-service', service)

if __name__ == '__main__':
    unittest.main()
