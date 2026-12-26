"""Exercise AI preferences with an isolated HOME, model list and secret store."""
import json
import os
from pathlib import Path
import shutil
import tempfile
import time
import unittest

from private_screen import PrivateScreen, QS, SWAY

SOURCE = os.environ.get("QUICKINTOSH_TEST_SOURCE")
SCENE = r"""import QtQuick
import Quickshell
import qs.ui.topbar.statusarea.ai
Scope {
    property var config: AiConfig
    Timer {
        running: true
        interval: 50
        repeat: true
        onTriggered: {
            if (!AiConfig.keysLoaded || AiConfig.ollamaModels.length !== 2) return
            stop()
            console.log("STATE", JSON.stringify([AiConfig.provider, AiConfig.ollamaModel,
                        AiConfig.getKey("local"), AiConfig.keyringAvailable, AiConfig.whisperLang]))
            for (let batch = 0; batch < 7; ++batch) {
                const start = Date.now()
                let length = 0
                for (let i = 0; i < 20000; ++i) length += AiConfig.getKey("local").length
                console.log("READS", batch, Date.now() - start, length)
            }
            AiConfig.removeKey("google")
            AiConfig.setKey("local", "test'雪")
            AiConfig.addCustomProvider("local", "https://example.invalid", "openai", "test")
            AiConfig.removeCustomProvider("unused")
            AiConfig.set("systemPrompt", "Olá\n世界 🌐")
            finish.start()
        }
    }
    Timer {
        id: finish
        interval: 50
        repeat: true
        onTriggered: if (AiConfig.cloudModel === "external") Qt.quit()
    }
}
"""


@unittest.skipUnless(SOURCE and QS and SWAY, "requires a built shell and Sway")
class Preferences(unittest.TestCase):
    def test_file(self):
        self.exercise(False)

    def test_keyring(self):
        self.exercise(True)

    def test_first_launch(self):
        self.exercise(False, fresh=True)

    def exercise(self, keyring, fresh=False):
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory)
            app = home / "app"
            app.mkdir()
            for item in Path(SOURCE).iterdir():
                if item.name != "shell.qml":
                    (app / item.name).symlink_to(item)
            (app / "shell.qml").write_text(SCENE)
            config = home / ".config/macos-shell/ai.json"
            if not fresh:
                config.parent.mkdir(parents=True)
                config.write_text(json.dumps(dict(provider="local", whisperLang="pt", ollamaModel="gone",
                    customProviders=[dict(id="local"), dict(id="unused")],
                    keys={"local": "file", "google": "old"})))
            tools = home / "bin"
            tools.mkdir()
            for name in ("sh", "cat", "mkdir", "dirname", "base64", "tail", "awk", "mktemp", "mv", "rm"):
                (tools / name).symlink_to(shutil.which(name))
            (tools / "ollama").write_text("#!/bin/sh\necho NAME\necho alpha 42\necho beta 43\n")
            (tools / "ollama").chmod(0o700)
            if keyring:
                fake = tools / "secret-tool"
                fake.write_text("""#!/bin/sh
case "$1" in
 lookup) [ "$2" = quickshell-ai-provider ] && [ "$3" = local ] && echo vault ;;
 store) [ "$4" = local ] && cat > "$HOME/stored" ;;
 clear) echo "$3" > "$HOME/removed" ;;
esac
""")
                fake.chmod(0o700)
            with PrivateScreen(home, extra={"PATH": str(tools)}) as screen:
                process = screen.shell(app)
                for _ in range(160):
                    if process.poll() is not None:
                        self.fail((home / "qs.log").read_text()[-900:])
                    if config.exists() and config.stat().st_mode & 0o777 == 0o600:
                        data = json.loads(config.read_text())
                        if data.get("systemPrompt") == "Olá\n世界 🌐":
                            break
                    time.sleep(.05)
                else:
                    self.fail("AI preferences were not saved with mode 0600")
                config.write_text(json.dumps(dict(data, cloudModel="external")))
                code = process.wait(timeout=5)
            log = (home / "qs.log").read_text()
            self.assertEqual(code, 0, log[-900:])
            if fresh:
                self.assertIn('STATE ["anthropic","alpha","",false,"fr"]', log, log[-900:])
            else:
                expected = '"vault",true' if keyring else '"file",false'
                self.assertIn('STATE ["local","alpha",' + expected + ',"pt"]', log, log[-900:])
            samples = [int(line.split()[-2]) for line in log.splitlines() if "qml: READS " in line]
            self.assertEqual(len(samples), 7)
            print("AI reads (ms)", samples[1:])
            self.assertEqual(data["systemPrompt"], "Olá\n世界 🌐")
            self.assertEqual(data["customProviders"], [dict(id="local", endpoint="https://example.invalid",
                                                            format="openai", model="test")])
            if keyring:
                self.assertNotIn("keys", data)
                self.assertEqual((home / "stored").read_text(), "test'雪")
                self.assertEqual((home / "removed").read_text(), "google\n")
            else:
                self.assertEqual(data["keys"], {"local": "test'雪"})
