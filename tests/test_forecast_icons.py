"""Check all widget weather conditions against the shipped island PNGs."""
import hashlib
import json
import os
from pathlib import Path
import tempfile
import unittest

import test_qml_interface as qml

SOURCE = Path(os.getenv("QUICKINTOSH_TEST_SOURCE", Path(__file__).resolve().parents[1] / "shell/src"))
CONDITIONS = {
    "sun": "clear-day", "moon": "clear-night", "partly": "partly-day",
    "partlyNight": "partly-night", "cloud": "overcast", "fog": "fog",
    "rain": "rain", "snow": "snow", "storm": "thunder",
}


class ForecastIcons(unittest.TestCase):
    def test_assets_match_provenance(self):
        directory = SOURCE / "island-shelf/icons/weather"
        manifest = json.loads((directory / "provenance.json").read_text())
        checksums = {row["file"]: row["sha256"] for row in manifest["assets"]}
        for key in CONDITIONS.values():
            file = directory / (key + ".png")
            self.assertEqual(hashlib.sha256(file.read_bytes()).hexdigest(), checksums[file.name])

    @unittest.skipUnless(qml.QS, "requires Quickshell")
    def test_changes_and_empty_state(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "island-shelf").symlink_to(SOURCE / "island-shelf", target_is_directory=True)
            component = "WeatherIconGlyph.qml"
            (root / component).write_bytes((SOURCE / "components" / component).read_bytes())
            output = qml.Interface.run_qml(self, directory, '''import QtQuick
import Quickshell
Scope {
    WeatherIconGlyph { id: symbol }
    Timer {
        property var cases: CASES
        property int step: 0
        running: true
        repeat: true
        interval: 30
        onTriggered: {
            const image = symbol.children[0]
            if (step === cases.length) {
                if (image.status !== Image.Null) { Qt.exit(3); return }
                console.log("FORECAST_OK")
                Qt.quit()
                return
            }
            const [kind, file] = cases[step]
            if (symbol.kind !== kind || image.status !== Image.Ready
                    || !image.source.toString().endsWith("/weather/" + file + ".png")
                    || symbol.width !== symbol.size || symbol.height !== symbol.size) {
                console.log("invalid", kind, image.source)
                Qt.exit(2)
                return
            }
            symbol.size = step % 2 ? 18 : 20
            symbol.kind = ++step < cases.length ? cases[step][0] : "../unknown"
        }
    }
}'''.replace("CASES", json.dumps(list(CONDITIONS.items()))))
            self.assertIn("FORECAST_OK", output)
            self.assertNotRegex(output, "TypeError|ReferenceError|Binding loop|Cannot open|Unable to assign")
