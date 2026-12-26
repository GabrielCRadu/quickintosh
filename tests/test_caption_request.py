"""Test the actual lock screen request lifecycle against a local worker."""
import hashlib
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import test_qml_interface as qml

ROOT = Path(os.getenv("QUICKINTOSH_TEST_SOURCE", Path(__file__).resolve().parents[1] / "shell/src"))


@unittest.skipUnless(qml.QS, "requires Quickshell")
class CaptionRequest(unittest.TestCase):
    def test_warm_cache_and_track_changes(self):
        with tempfile.TemporaryDirectory() as directory, patch.dict(os.environ, {"HOME": directory}):
            root = Path(directory)
            (root / "ui").symlink_to(ROOT / "ui", target_is_directory=True)
            (root / "island-shelf").symlink_to(ROOT / "island-shelf", target_is_directory=True)
            cache = root / ".cache/quickintosh/lyrics"
            cache.mkdir(parents=True)
            key = hashlib.md5("QA|Olá".encode(), usedforsecurity=False).hexdigest()[:16]
            (cache / (key + ".json")).write_text(json.dumps({"synced": "[00:03]A"}))
            helper = root / "assets/lockscreen/caption-source.py"
            helper.parent.mkdir(parents=True)
            helper.write_text('''import json, pathlib, sys, time
with pathlib.Path(__file__).with_suffix(".log").open("a") as log:
    print(json.dumps(sys.argv[1:]), file=log)
if sys.argv[2] == "slow":
    time.sleep(1.5)
print(json.dumps({"plain": sys.argv[2]}))
''')
            output = qml.Interface.run_qml(self, directory, '''import QtQuick
import Quickshell
import qs.ui.lockscreen.mac as Lock
Scope {
    QtObject {
        id: fixture
        property string trackArtist: "QA"
        property string trackTitle: "Olá"
        property bool lengthSupported: true
        property real length: 64.8
    }
    Lock.CaptionRequest {
        id: captions
        player: fixture
        onLinesChanged: if (lines[0]?.text === "slow") Qt.exit(4)
    }
    Timer {
        interval: 800
        repeat: true
        running: true
        property int step: 0
        onTriggered: {
            if (++step === 1) {
                if (captions.phase !== "synced" || captions.lines[0].t !== 3) { Qt.exit(2); return }
                fixture.trackTitle = "slow"
            } else if (step === 2) {
                fixture.trackTitle = "skipped"
                fixture.trackTitle = "next & final"
            } else if (step === 4) {
                if (captions.phase !== "plain" || captions.lines[0].text !== "next & final") { Qt.exit(3); return }
                captions.player = null
            } else if (step === 5) {
                if (captions.active || captions.phase !== "idle" || captions.lines.length) { Qt.exit(5); return }
                console.log("CAPTIONS_OK")
                Qt.quit()
            }
        }
    }
}''')
            self.assertIn("CAPTIONS_OK", output)
            self.assertNotRegex(output, "TypeError|ReferenceError|Binding loop")
            calls = helper.with_suffix(".log").read_text().splitlines()
            self.assertEqual(list(map(json.loads, calls)), [["QA", "slow", "65"], ["QA", "next & final", "65"]])
