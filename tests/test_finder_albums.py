"""Check the native album store across processes without a display or user data."""
from pathlib import Path
import os
import shlex
import subprocess
import tempfile
import unittest


class FinderAlbums(unittest.TestCase):
    def test_album_store(self):
        repo = Path(__file__).resolve().parents[1]
        with tempfile.TemporaryDirectory() as temp:
            home = Path(temp)
            keys = 'TEMPLATES PUBLICSHARE MUSIC PICTURES DOCUMENTS DOWNLOAD DESKTOP'.split()
            names = 'Modelos Público Músicas Imagens Documentos Downloads Desktop'.split()
            (home/'user-dirs.dirs').write_text(''.join(
                f'XDG_{key}_DIR="$HOME/{name}"\n' for key, name in zip(keys, names)))
            flags = subprocess.check_output(['pkg-config', '--cflags', '--libs', 'gtk4'], text=True)
            binary = home/'albums'
            subprocess.run(['cc', '-I', repo/'modules/quickintosh/finder',
                            repo/'tests/fixtures/finder-albums.c', *shlex.split(flags),
                            '-o', binary], check=True)
            env = dict(os.environ, HOME=temp, XDG_CONFIG_HOME=temp)
            subprocess.run([binary], env=env, check=True)
            subprocess.run([binary, 'empty'], env=env, check=True)
            store = home/'quickintosh/finder-sidebar'
            legacy = home/'quickintosh/finder-albums'
            legacy.write_text("[('file:///directory', 'Custom label')]")
            store.unlink()
            subprocess.run([binary, 'migrate'], env=env, check=True)
            self.assertIn("Custom label", store.read_text())
            self.assertEqual(legacy.read_text(), "[('file:///directory', 'Custom label')]")
            store.write_text('broken')
            subprocess.run([binary, 'bad'], env=env, check=True)
            self.assertEqual(store.read_text(), 'broken')


if __name__ == '__main__':
    unittest.main()
