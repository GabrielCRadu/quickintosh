"""Use a local stub to check track changes without contacting a media service."""
import os
from pathlib import Path
import tempfile
import unittest

import test_qml_interface as qml

SOURCE = Path(os.getenv("QUICKINTOSH_TEST_SOURCE", Path(__file__).resolve().parents[1] / "shell/src"))


@unittest.skipUnless(qml.QS, "requires Quickshell")
class ArtworkClip(unittest.TestCase):
    def test_request_lifetime(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / "lock").symlink_to(SOURCE / "ui/lockscreen/mac", target_is_directory=True)
            helper = root / "assets/lockscreen/spotify-canvas.py"
            helper.parent.mkdir(parents=True)
            helper.write_text('''import pathlib, sys, time
track = sys.argv[1]
with pathlib.Path(__file__).with_suffix(".log").open("a") as log:
    print(track, file=log)
if track.startswith("A"):
    time.sleep(1.4)
print("/tmp/" + track + ".mp4")
''')
            output = qml.Interface.run_qml(self, directory, '''import QtQuick
import Quickshell
import qs.lock as Lock
Scope {
    id: test
    readonly property string first: "AAAAAAAAAAAAAAAAAAAAAA"
    readonly property string nextId: "bB12345678901234567890"
    Lock.ArtworkClip {
        id: lookup
        player: ({ metadata: { "xesam:url": "spotify:track:" + test.first } })
        onPathChanged: if (path && path !== "/tmp/" + test.nextId + ".mp4") Qt.exit(5)
    }
    Component.onCompleted: {
        const id = test.nextId
        if (lookup.identify(null) || lookup.identify({identity:"other"}) ||
            lookup.identify({uniqueId:"spotify:track:" + id + "X"}) ||
            lookup.identify({uniqueId:"/com/spotify/track/" + id}) !== id ||
            lookup.identify({identity:"Spotify", trackArtist:"one", trackTitle:"two"}) !== "one two" ||
            lookup.identify({metadata:{"xesam:url":"https://open.spotify.com/track/" + id + "?x=1"}}) !== id)
            Qt.exit(2)
    }
    Timer {
        running: true
        repeat: true
        interval: 250
        property int tick: 0
        onTriggered: {
            ++tick
            if (tick === 4) {
                if (!lookup.active) { Qt.exit(3); return }
                lookup.player = {identity:"Spotify", trackTitle:"skipped"}
                lookup.player = {metadata:{"mpris:trackid":"/com/spotify/track/" + test.nextId}}
            }
            if (tick === 11) {
                if (lookup.path !== "/tmp/" + test.nextId + ".mp4") { Qt.exit(4); return }
                lookup.player = null
            }
            if (tick === 15) {
                if (lookup.active || lookup.path) { Qt.exit(6); return }
                console.log("CLIP_OK")
                Qt.quit()
            }
        }
    }
}''')
            self.assertIn("CLIP_OK", output)
            self.assertNotRegex(output, "TypeError|ReferenceError|Binding loop")
            self.assertEqual(helper.with_suffix(".log").read_text().splitlines(),
                             ["A" * 22, "bB12345678901234567890"])
