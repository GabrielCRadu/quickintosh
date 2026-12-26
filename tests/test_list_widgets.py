"""Check draft handling and persisted list data on a private desktop."""
import json
import os
from pathlib import Path
import tempfile
import unittest

from private_screen import PrivateScreen, QS, SWAY


SOURCE = os.environ.get("QUICKINTOSH_TEST_SOURCE")
SCENE = """import QtQuick
import QtTest
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.ui.widgets.types as Widgets

ShellRoot {
    PanelWindow {
        id: window
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        implicitWidth: 700
        implicitHeight: 350
        TestCase { id: keys; when: false; name: "Drafts" }
        readonly property var palette: ({primary:"black", secondary:"gray", tertiary:"gray",
                                         divider:"gray", surface:"white"})
        Widgets.NotesWidget { id: notes; width: 338; height: 338; size: "l"; look: window.palette }
        Widgets.TasksWidget { id: tasks; width: 338; height: 338; size: "l"; x: 350; look: notes.look }
        Timer {
            interval: 500
            running: true
            onTriggered: {
                notes.openEditor()
                keys.keyClick("a")
                tasks.forceActiveFocus()
                if (notes.adding || NotesState.notes[0]?.text !== "a") return Qt.exit(2)
                notes.openEditor()
                keys.keyClick("b")
                keys.keyClick(Qt.Key_Escape)
                if (notes.adding || NotesState.notes.length !== 1) return Qt.exit(3)
                tasks.openEditor()
                keys.keyClick("c")
                keys.keyClick(Qt.Key_Return)
                keys.keyClick("d")
                notes.forceActiveFocus()
                if (tasks.adding || TasksState.tasks.length !== 1
                        || TasksState.tasks[0].text !== "c" || WidgetState.typing) return Qt.exit(4)
                for (let batch = 0; batch < 7; ++batch) {
                    const start = Date.now()
                    for (let i = 0; i < 60; ++i) {
                        tasks.openEditor()
                        tasks.closeEditor()
                        notes.openEditor()
                        notes.closeEditor()
                    }
                    console.log("LIST_MS", Date.now() - start)
                }
                done.start()
            }
        }
        Timer { id: done; interval: 400; onTriggered: Qt.exit(WidgetState.typing ? 5 : 0) }
    }
}
"""


@unittest.skipUnless(SOURCE and QS and SWAY, "requires compiled shell and private compositor")
class ListWidgets(unittest.TestCase):
    def test_drafts(self):
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory)
            notes = home / ".config/quickintosh/core/notes.json"
            tasks = home / ".cache/quickshell/spotlight_todos.json"
            for path, data in [(notes, {"list": []}), (tasks, [])]:
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(json.dumps(data))
            app = home / "app"
            app.mkdir()
            for item in Path(SOURCE).iterdir():
                if item.name != "shell.qml":
                    (app / item.name).symlink_to(item)
            (app / "shell.qml").write_text(SCENE)
            extra = {}
            if os.getenv("QUICKINTOSH_TEST_DRM"):
                extra.update(WLR_RENDERER="gles2", WLR_RENDER_DRM_DEVICE=os.environ["QUICKINTOSH_TEST_DRM"],
                             LIBGL_ALWAYS_SOFTWARE="0")
            with PrivateScreen(home, extra=extra) as screen:
                code = screen.shell(app).wait(timeout=30)
            log = (home / "qs.log").read_text()
            self.assertEqual(code, 0, log[-1100:])
            self.assertNotRegex(log, "TypeError|ReferenceError|Binding loop|Unable to assign")
            self.assertEqual([row["text"] for row in json.loads(notes.read_text())["list"]], ["a"])
            self.assertEqual([row["text"] for row in json.loads(tasks.read_text())], ["c"])
            timings = [int(line.split()[-1]) for line in log.splitlines() if "LIST_MS " in line]
            self.assertEqual(len(timings), 7)
            print("120 editor cycles (ms)", timings[1:])
