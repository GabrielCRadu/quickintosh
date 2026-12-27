"""Exercise command completion and validation with synthetic local data."""
import json
import os
import subprocess
from pathlib import Path
import tempfile
import unittest

from private_screen import PrivateScreen, QS, SWAY

SOURCE = os.getenv("QUICKINTOSH_TEST_SOURCE")
SCENE = r"""import QtQuick
import Quickshell
import qs.services
import qs.ui.topbar.statusarea.ai

Scope {
    Timer {
        interval: 80
        repeat: true
        running: true
        onTriggered: {
            if (!AiConfig.keysLoaded || !AiChats.loaded || !I18n.ready) return
            stop()
            AiConfig.provider = "openai"
            AiConfig.customProviders = [{id:"relay", model:"small"}]
            AiConfig.credentials = {relay:"synthetic"}
            AiChats.chats = [{id:"chat_1_1", title:"Notes", updatedAt:1000000000}]
            const cases = [
                "", "ordinary message", "/", "/ ", "/M", "/help", "/clear", "/unknown", "/chat ",
                "/chat l", "/chat list", "/chat clear", "/chat new", "/chat load ", "/chat delete chat_1_1",
                "/chat delete missing", "/model ", "/model set ", "/model set custom name", "/model set x ",
                "/provider ", "/provider set ", "/provider set unknown", "/provider set OLLAMA ",
                "/provider set openai ", "/provider set relay ", "/provider set openai key ",
                "/provider set openai key synthetic ", "/provider set relay invalid", "/key ", "/key set ",
                "/key remove ", "/key remove relay", "/key remove openai", "/key set ollama x",
                "/key set relay ", "/key set relay value ", "/add ", "/add openai ", "/add local ",
                "/add local https://example.invalid ", "/add local https://example.invalid gemini ",
                "/add local https://example.invalid gemini model ", "/add local bad", "/chat load chat_1_1"
            ]
            function record(line) {
                console.log("COMMAND_CASE", JSON.stringify([line, AiCommands.isSlashCommand(line),
                            AiCommands.validate(line), AiCommands.suggest(line)]))
            }
            cases.forEach(record)
            AiConfig.credentials = {}
            AiChats.chats = []
            AiConfig.provider = "ollama"
            AiConfig.ollamaModels = []
            for (const line of ["/chat load ", "/key remove ", "/model set ", "/model set missing"]) record(line)
            AiConfig.ollamaModels = ["test", "test two"]
            for (const line of ["/model set tes", "/model set missing", "/model set test two"]) record(line)
            const rows = []
            for (let i = 0; i < 100; ++i) rows.push({id:"chat_" + i, title:"Title " + i, updatedAt:1000000000})
            AiChats.chats = rows
            for (let i = 0; i < 7; ++i) {
                const start = Date.now()
                for (let j = 0; j < 40; ++j) {
                    const result = AiCommands.suggest("/chat load ")
                    if (result.length !== 100 || result[99].label !== "Title 99") return Qt.exit(2)
                }
                console.log("COMMAND_MS", Date.now() - start)
            }
            Qt.quit()
        }
    }
}
"""


@unittest.skipUnless(SOURCE and QS and SWAY, "requires compiled shell and private compositor")
class Commands(unittest.TestCase):
    def test_completion(self):
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory)
            app = home / "app"
            app.mkdir()
            for item in Path(SOURCE).iterdir():
                if item.name != "shell.qml":
                    (app / item.name).symlink_to(item)
            (app / "shell.qml").write_text(SCENE)
            with PrivateScreen(home) as screen:
                process = screen.shell(app)
                try:
                    code = process.wait(timeout=10)
                except subprocess.TimeoutExpired:
                    self.fail((home / "qs.log").read_text()[-1200:])
            log = (home / "qs.log").read_text()
            self.assertEqual(code, 0, log[-900:])
            self.assertNotRegex(log, "TypeError|ReferenceError|Binding loop|Unable to assign")
            cases = [json.loads(line.split("COMMAND_CASE ", 1)[1]) for line in log.splitlines()
                     if "COMMAND_CASE " in line]
            timings = [int(line.split()[-1]) for line in log.splitlines() if "COMMAND_MS " in line]
            self.assertEqual(len(timings), 7)
            print("40 history completions (ms)", timings[1:])
            if os.getenv("QI_COMMAND_REPORT"):
                Path(os.environ["QI_COMMAND_REPORT"]).write_text(json.dumps(cases, sort_keys=True))
            self.assertEqual(len(cases), 52)
            first = {}
            for line, slash, validation, hints in cases:
                first.setdefault(line, (slash, validation, hints))
            self.assertEqual([item["value"] for item in first["/"][2]],
                             ["model", "provider", "key", "add", "chat", "clear", "help"])
            self.assertFalse(first["ordinary message"][0])
            self.assertEqual(first["/chat load "][2][0]["label"], "Notes")
            self.assertEqual(first["/key remove "][2][0]["value"], "relay")
            self.assertTrue(first["/provider set relay "][2][0]["submitNow"])
            for line in ["/unknown", "/key set ollama x", "/chat delete missing",
                         "/provider set relay invalid", "/add openai ", "/add local bad"]:
                self.assertFalse(first[line][1]["ok"], line)
            self.assertTrue(cases[-1][2]["ok"])
            self.assertFalse(cases[-2][2]["ok"])
            self.assertTrue(cases[-2][3][0]["nonInsertable"])
