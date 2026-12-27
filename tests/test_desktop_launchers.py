"""Read synthetic desktop launchers without executing their contents."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

from private_screen import PrivateScreen, QS, SWAY

SOURCE = os.getenv("QUICKINTOSH_TEST_SOURCE")
SCRIPT = Path(__file__).resolve().parents[1] / "shell/src/desktop-files/launchers.sh"
SCENE = """import QtQuick
import Quickshell
import qs.services

Scope {
    Connections {
        target: DesktopFiles
        function onLauncherIconsChanged() {
            if (DesktopFiles.launcherIcons["alias.desktop"]) {
                console.log("LAUNCHERS", JSON.stringify(DesktopFiles.launcherIcons))
                Qt.quit()
            }
        }
    }
    Component.onCompleted: DesktopFiles.scanLaunchers()
}
"""


class LauncherTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        self.desktop = self.home / "Desktop"
        self.desktop.mkdir()
        files = {
            "A tab\tand\nline.desktop": "Name=app\nIcon=first\nIcon=second\n",
            ".oculto.desktop": "Icon=  ação \\ x  \r\n",
            "last.desktop": "Icon=$(echo literal)",
            "empty.desktop": "Icon=\nIcon=ignored\n",
            "absent.desktop": "NotIcon=ignored\n",
            "other.txt": "Icon=ignored\n",
        }
        for name, content in files.items():
            (self.desktop / name).write_text(content)
        (self.desktop / "alias.desktop").symlink_to("last.desktop")
        (self.desktop / "broken.desktop").symlink_to("missing")
        (self.desktop / "folder.desktop").mkdir()
        self.expected = {"A tab\tand\nline.desktop": "first", ".oculto.desktop": "  ação \\ x  \r",
                         "last.desktop": "$(echo literal)", "alias.desktop": "$(echo literal)"}

    def test_scan_with_only_shell_builtins(self):
        raw = subprocess.check_output(["/bin/sh", SCRIPT, self.desktop], env={"PATH": ""})
        fields = raw.decode().split("\0")
        self.assertEqual(fields.pop(), "")
        self.assertEqual(len(fields), 10)
        self.assertEqual(dict(zip(fields[::2], fields[1::2])), {**self.expected, "empty.desktop": ""})

    @unittest.skipUnless(SOURCE and QS and SWAY, "requires compiled shell and private compositor")
    def test_service_map(self):
        app = self.home / "app"
        app.mkdir()
        for item in Path(SOURCE).iterdir():
            if item.name != "shell.qml":
                (app / item.name).symlink_to(item)
        (app / "shell.qml").write_text(SCENE)
        with PrivateScreen(self.home) as screen:
            process = screen.shell(app)
            try:
                code = process.wait(timeout=10)
            except subprocess.TimeoutExpired:
                self.fail((self.home / "qs.log").read_text()[-1200:])
        log = (self.home / "qs.log").read_text()
        self.assertEqual(code, 0, log[-900:])
        results = [json.loads(line.split("LAUNCHERS ", 1)[1]) for line in log.splitlines()
                   if "LAUNCHERS " in line]
        self.assertEqual(results, [{name: icon.strip() for name, icon in self.expected.items()}])
