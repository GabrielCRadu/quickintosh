"""Check cue navigation in an isolated window with synthetic labels."""
import os
from pathlib import Path
import tempfile
import unittest

import test_qml_interface as qml

SOURCE = Path(os.getenv("QUICKINTOSH_TEST_SOURCE", Path(__file__).resolve().parents[1] / "shell/src"))


@unittest.skipUnless(qml.QS, "requires Quickshell")
class CueSheet(unittest.TestCase):
    def test_seek_and_manual_scroll(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "lock").symlink_to(SOURCE / "ui/lockscreen/mac", target_is_directory=True)
            services = root / "services"
            services.mkdir()
            (services / "qmldir").write_text("singleton RenderingState RenderingState.qml\nsingleton I18n I18n.qml\n")
            for name, body in [("RenderingState", "property bool ambientAnimations: false"),
                               ("I18n", "function tr(text) { return text }")]:
                (services / (name + ".qml")).write_text("pragma Singleton\nimport QtQuick\nQtObject {" + body + "}")
            output = qml.Interface.run_qml(self, directory, '''import QtQuick
import QtTest
import Quickshell
import qs.lock as Lock
Scope {
    TestCase { id: pointer; when: false; name: "CuePointer" }
    Window {
        visible: true
        width: 400
        height: 300
        Lock.CueSheet {
            id: sheet
            anchors.fill: parent
            unit: 1
            family: "Sans"
            lines: [{t: 3, text: "A"}, {t: 6, text: ""}, {t: 9, text: "C"}]
            selected: 0
            status: "synced"
            seekable: true
            property int last: 0
            onJump: seconds => last = seconds
        }
    }
    Timer {
        interval: 900
        repeat: true
        running: true
        property int tick: 0
        onTriggered: {
            if (tick === 0) {
                pointer.mouseClick(sheet, 50, 104)
                if (sheet.last !== 3) { Qt.exit(2); return }
                sheet.last = 0
                sheet.seekable = false
                pointer.mouseClick(sheet, 50, 104)
                if (sheet.last !== 0) { Qt.exit(3); return }
                sheet.selected = 1
                sheet.seekable = true
            } else if (tick === 1) {
                pointer.mouseClick(sheet, 50, 104)
                if (sheet.last !== 6) { Qt.exit(4); return }
                pointer.mouseWheel(sheet, 50, 104, 0, -120)
            } else if (tick === 2) {
                if (sheet.scroll !== 72) { Qt.exit(5); return }
            } else if (tick === 6) {
                if (sheet.scroll !== 0) { Qt.exit(6); return }
                sheet.status = "plain"
                sheet.last = 0
                pointer.mouseClick(sheet, 50, 104)
                if (sheet.last) { Qt.exit(7); return }
                console.log("CUES_OK")
                Qt.quit()
            }
            ++tick
        }
    }
}''')
            self.assertIn("CUES_OK", output)
            self.assertNotRegex(output, "TypeError|ReferenceError|Binding loop")
