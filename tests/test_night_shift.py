"""Exercise NightShift offscreen with a private runtime and fake display tools."""
import os
from pathlib import Path
import shutil
import socket
import subprocess
import tempfile
import unittest

SOURCE = Path(__file__).resolve().parents[1] / "shell/src"
QS = os.getenv("QUICKINTOSH_TEST_QS") or shutil.which("qs")


class NightShift(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        self.path = self.home / "hypr/test/.hyprsunset.sock"
        self.path.parent.mkdir(parents=True)
        self.env = dict(HOME=temp.name, XDG_RUNTIME_DIR=temp.name,
                        HYPRLAND_INSTANCE_SIGNATURE="test", QT_QPA_PLATFORM="offscreen",
                        DBUS_SESSION_BUS_ADDRESS="unix:path=" + temp.name + "/none",
                        PATH=temp.name + ":" + os.environ["PATH"])
        for name, script in {
            "hyprsunset": 'echo start >> "$HOME/log"\necho "$2" > "$HOME/value"\nexec sleep 20',
            "hyprctl": '''if [ "$2" = identity ]; then echo reset >> "$HOME/log"
elif [ -n "$3" ]; then echo "$3" > "$HOME/value"
else cat "$HOME/value"; fi''',
        }.items():
            tool = self.home / name
            tool.write_text("#!/bin/sh\n" + script + "\n")
            tool.chmod(0o700)

    def listen(self):
        listener = socket.socket(socket.AF_UNIX)
        self.addCleanup(listener.close)
        listener.bind(str(self.path))
        listener.listen()

    def test_unreachable_foreign_listener_is_preserved(self):
        self.listen()
        self.path.unlink()
        result = subprocess.run(["python3", SOURCE / "tools/night-shift.py", "4000"],
                                env=self.env, timeout=4)
        self.assertEqual(result.returncode, 1)
        self.assertFalse((self.home / "log").exists())

    @unittest.skipUnless(QS, "Quickshell required")
    def test_toggle(self):
        (self.home / "tools").symlink_to(SOURCE / "tools")
        services = self.home / "services"
        services.mkdir()
        shutil.copy(SOURCE / "services/NightShift.qml", services)
        (services / "qmldir").write_text("singleton NightShift NightShift.qml\nsingleton ShellConfig ShellConfig.qml\n")
        (services / "ShellConfig.qml").write_text("""pragma Singleton
import QtQuick
QtObject {
 readonly property bool ready: true
 property QtObject options: QtObject {
  property QtObject session: QtObject {
   property bool nightShift: true
   property int nightTemperature: 4000
  }
 }
}
""")
        (self.home / "shell.qml").write_text("""import QtQuick
import Quickshell
import qs.services
Scope {
 property int step: 0
 Component.onCompleted: NightShift.runtimeOwner = true
 Timer {
  interval: 80; running: true; repeat: true
  onTriggered: {
   if (!NightShift.applied) return
   if (step === 0) { step++; NightShift.setTemperature(3200) }
   else if (step === 1 && NightShift.temperature === 3200) {
    step++; NightShift.toggle()
   }
  }
 }
 Timer {
  running: step === 2; interval: 500
  onTriggered: { if (!NightShift.enabled && NightShift.available) console.log("SHIFT_OK"); Qt.quit() }
 }
}
""")
        # Fail the first launch, then verify automatic recovery without a toggle.
        tool = self.home / "hyprsunset"
        tool.write_text(tool.read_text().replace("echo start",
            'if mkdir "$HOME/first"; then exit 1; fi\necho start'))
        for external in (False, True):
            with self.subTest(external=external):
                if external:
                    self.listen()
                log = self.home / "log"
                log.unlink(missing_ok=True)
                result = subprocess.run([QS, "-p", self.home], env=self.env, timeout=8,
                                        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
                self.assertIn("SHIFT_OK", result.stdout, result.stdout[-2000:])
                self.assertEqual(log.read_text().strip(), "reset" if external else "start")
                self.assertEqual((self.home / "value").read_text().strip(), "3200")


if __name__ == "__main__":
    unittest.main()
