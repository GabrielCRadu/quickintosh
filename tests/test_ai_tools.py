"""Run only local fixture actions on a private desktop, with a temporary home."""
import json
import os
from pathlib import Path
import tempfile
import unittest

from private_screen import PrivateScreen, QS, SWAY

SOURCE = os.getenv("QUICKINTOSH_TEST_SOURCE")
SCENE = r"""import QtQuick
import Quickshell
import qs.ui.topbar.statusarea.ai

Scope {
    id: test
    property var blocked: []
    property var outputs: []
    readonly property string home: Quickshell.env("HOME")
    AiTools {
        id: tools
        blockedCallback: (command, reason) => test.blocked.push([command, reason])
        resultCallback: result => {
            test.outputs.push(result)
            Qt.callLater(test.next)
        }
    }
    function next() {
        if (tools.busy) return Qt.exit(5)
        if (tools.current) {
            tools.approveCurrent()
            tools.approveCurrent()
            return
        }
        console.log("OUTPUTS", JSON.stringify(outputs))
        Qt.quit()
    }
    Timer {
        running: true
        interval: 200
        onTriggered: {
            const block = "```run\nprintf local\n```\n```read\n/tmp/sample\n```\n"
            const many = block.repeat(80)
            for (let batch = 0; batch < 7; ++batch) {
                const start = Date.now()
                for (let i = 0; i < 40; ++i) {
                    if (tools.parseActions(many) !== 160 || tools.current.cmd !== "printf local") return Qt.exit(1)
                    tools.clearQueue()
                }
                console.log("PARSE_MS", Date.now() - start)
            }
            const input = "```edit path=/tmp/sample\n<<<OLD\nabc\n===\ndef\n>>>\n```"
            if (tools.parseActions(input) !== 1 || tools.current.edits[0].newText !== "def") return Qt.exit(2)
            tools.clearQueue()
            if (tools.enqueueFromToolCall("write", {path:"/boot/test", content:"no"})
                    || tools.enqueueFromToolCall("run", {command:"userdel nobody-here"})
                    || test.blocked.length !== 2 || tools.current) return Qt.exit(3)
            test.begin()
        }
    }
    function begin() {
        const path = home + "/sub/note.txt"
        tools.enqueueFromToolCall("run", {command:"printf demo"})
        tools.enqueueFromToolCall("write", {path, content:"é one\ntwo"})
        tools.enqueueFromToolCall("edit", {path, old_text:"two", new_text:"2"})
        tools.enqueueFromToolCall("read", {path})
        if (tools.queue.length !== 4) return Qt.exit(4)
        test.next()
    }
}
"""


@unittest.skipUnless(SOURCE and QS and SWAY, "requires compiled shell and private compositor")
class Actions(unittest.TestCase):
    def evaluate(self, scene, verify):
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory)
            app = home / "app"
            app.mkdir()
            for item in Path(SOURCE).iterdir():
                if item.name != "shell.qml":
                    (app / item.name).symlink_to(item)
            (app / "shell.qml").write_text(scene)
            with PrivateScreen(home) as screen:
                code = screen.shell(app).wait(timeout=30)
            log = (home / "qs.log").read_text()
            self.assertEqual(code, 0, log[-1400:])
            self.assertNotRegex(log, "TypeError|ReferenceError|Binding loop|Unable to assign")
            timings = [int(line.split()[-1]) for line in log.splitlines() if "PARSE_MS " in line]
            self.assertEqual(len(timings), 7)
            print("6400 parsed actions (ms)", timings[1:])
            outputs = [json.loads(line.split("OUTPUTS ", 1)[1]) for line in log.splitlines() if "OUTPUTS " in line]
            self.assertEqual(len(outputs), 1)
            verify(home, outputs[0])

    def test_approved_actions(self):
        def verify(home, outputs):
            path = home / "sub/note.txt"
            self.assertEqual(path.read_text(), "é one\n2")
            self.assertEqual(outputs, ["demo", f"Fichier écrit : {path}",
                f"Fichier modifié : {path} (1/1 remplacement(s) appliqué(s))", "é one\n2"])
        self.evaluate(SCENE, verify)

    def test_files_and_rejection(self):
        scenario = SCENE.split("    function begin()")[0] + r"""
    function begin() {
        const path = home + "/d'água/test $1.txt"
        const content = "  first\n" + "😺".repeat(40000) + "\nlast\n\n"
        if (tools.enqueueFromToolCall("edit", {path})
                || tools.enqueueFromToolCall("write", {path:"/tmp/../boot/no", content:"x"})
                || tools.enqueueFromToolCall("write", {path:"/etc//shadow", content:"x"})) return Qt.exit(6)
        tools.enqueueFromToolCall("write", {path:home + "/rejected", content:"no"})
        tools.enqueueFromToolCall("write", {path, content})
        tools.enqueueFromToolCall("edit", {path, old_text:"first", new_text:"$&"})
        tools.enqueueFromToolCall("edit", {path, old_text:"missing", new_text:"lost"})
        tools.enqueueFromToolCall("edit", {path:home + "/absent", old_text:"", new_text:"lost"})
        tools.enqueueFromToolCall("run", {command:"printf out; printf err >&2"})
        tools.enqueueFromToolCall("write", {path:home + "/empty", content:""})
        tools.rejectCurrent()
    }
}
"""
        def verify(home, outputs):
            self.assertEqual(len(outputs), 7)
            self.assertFalse((home / "rejected").exists())
            self.assertFalse((home / "absent").exists())
            self.assertEqual((home / "empty").read_bytes(), b"")
            self.assertEqual((home / "d'água/test $1.txt").read_text(), "  $&\n" + "😺" * 40000 + "\nlast\n\n")
            self.assertIn("aucun des blocs", outputs[3])
            self.assertIn("Échec de lecture", outputs[4])
            self.assertEqual(outputs[5], "out\nstderr: err")
        self.evaluate(scenario, verify)

    def test_clear_during_approval(self):
        scenario = SCENE.split("    function begin()")[0] + r"""
    function begin() {
        tools.enqueueFromToolCall("run", {command:"printf stale"})
        tools.approveCurrent()
        tools.rejectCurrent()
        tools.clearQueue()
        tools.enqueueFromToolCall("run", {command:"printf fresh"})
        waitForIdle.start()
    }
    Timer {
        id: waitForIdle
        interval: 20
        repeat: true
        onTriggered: {
            if (tools.busy) return
            stop()
            if (test.outputs.length || tools.current?.cmd !== "printf fresh") return Qt.exit(7)
            test.next()
        }
    }
}
"""
        self.evaluate(scenario, lambda home, outputs: self.assertEqual(outputs, ["fresh"]))
