"""What the VM test blames on Quickintosh after an uninstall, and what it leaves to the distribution's own upgrades."""
import gzip
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).parent/'vm'))
import vmtest


class Compare(unittest.TestCase):
    def left(self, added, glibc='2'):
        """The problems after an install that added these files while glibc went from 1 to this version."""
        with tempfile.TemporaryDirectory() as folder:
            def snapshot(name, version, files):
                target = Path(folder, name)
                target.mkdir()
                (target/'packages').write_text(f'glibc {version}\nnano 1\n')
                (target/'files').write_text('\n'.join(['/etc/locale.gen', '/etc/nanorc', *files])+'\n')
                (target/'owned.gz').write_bytes(gzip.compress(b'/etc/locale.gen\tglibc\n/etc/nanorc\tnano\n'))
                return target
            return vmtest.compare(snapshot('before', '1', []), snapshot('after', glibc, added))

    def test_the_new_default_an_upgrade_saves_beside_an_edited_file_is_the_upgrades(self):
        for suffix in ('.pacnew', '.rpmnew', '.dpkg-dist', '.ucf-dist'):
            self.assertEqual(self.left(['/etc/locale.gen'+suffix]), [])

    def test_everything_else_is_still_reported(self):
        for path, glibc in (('/etc/locale.gen.pacnew', '1'),   # nothing was upgraded
                            ('/etc/nanorc.pacnew', '2'),       # another package's file
                            ('/etc/unknown.pacnew', '2'),      # nobody's file
                            ('/etc/locale.gen.pacsave', '2'),  # a removal's copy, not an upgrade's
                            ('/etc/locale.gen.bak', '2')):
            self.assertEqual(self.left([path], glibc), ['files left behind: '+path])


if __name__ == '__main__':
    unittest.main()
