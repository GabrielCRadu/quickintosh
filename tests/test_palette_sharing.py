"""Check real artwork decoding and ownership across independent palette consumers."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

from private_screen import PrivateScreen, QS, SWAY

SOURCE = os.getenv("QUICKINTOSH_TEST_SOURCE")
SCENE = r"""import QtQuick
import Quickshell
import qs.ui.widgets.types as Widgets

ShellRoot {
    id: review
    readonly property url mountain: Qt.resolvedUrl("assets/wallpapers/daniel-leone.jpg")
    readonly property url coast: Qt.resolvedUrl("assets/wallpapers/jonatan.jpg")
    property QtObject original: null
    property QtObject alternate: null
    property color firstColor: "transparent"
    property color secondColor: "transparent"
    property int stage: 0
    property int settled: 0

    component Face: Widgets.AlbumPalette {
        width: 140
        height: 140
        dark: false
        playingSource: true
        artwork: review.mountain
    }

    PanelWindow {
        implicitWidth: 420
        implicitHeight: 140
        anchors { top: true; left: true }
        Loader { id: owner; sourceComponent: Face {} }
        Face { id: peer; x: 140; dark: true }
        Face { id: other; x: 280; artwork: review.coast }
    }

    function fail(message) {
        console.log("PALETTE_FAIL", stage, message)
        Qt.exit(2)
    }

    function matches(face, probe, color) {
        return !!probe && face.probe === probe && face.tinted && Qt.colorEqual(face.sample, color)
    }

    function detached(face) {
        return face.probe === null && !face.tinted && face.sample.a === 0
    }

    Timer {
        interval: 50
        running: true
        repeat: true
        onTriggered: {
            const card = owner.item
            switch (review.stage) {
            case 0:
                if (!card?.tinted || !peer.tinted || !other.tinted) return
                review.original = card.probe
                review.alternate = other.probe
                review.firstColor = card.sample
                review.secondColor = other.sample
                if (!review.alternate || review.original === review.alternate ||
                    !review.matches(peer, review.original, review.firstColor) ||
                    Qt.colorEqual(review.firstColor, review.secondColor))
                    return review.fail("expected two distinct photos and one shared sampler per URL")
                owner.active = false
                break
            case 1:
                if (card) return
                if (!review.matches(peer, review.original, review.firstColor))
                    return review.fail("destroying one consumer interrupted another")
                owner.active = true
                break
            case 2:
                if (!card?.tinted) return
                if (!review.matches(card, review.original, review.firstColor))
                    return review.fail("recreated consumer did not join the active sampler")
                // The intermediate request must never overwrite the final photo.
                card.artwork = Qt.resolvedUrl("assets/wallpapers/1760340810.jpg")
                card.artwork = review.coast
                break
            case 3:
                if (!review.matches(card, review.alternate, review.secondColor) ||
                    !review.matches(peer, review.original, review.firstColor))
                    return review.fail("a stale or unrelated photo reached the consumer")
                if (++review.settled < 15) return
                peer.visible = false
                other.playingSource = false
                break
            case 4:
                if (!review.detached(peer) || !review.detached(other) ||
                    !review.matches(card, review.alternate, review.secondColor))
                    return review.fail("hidden and inactive consumers must release their samplers")
                if (review.original) return
                peer.artwork = review.coast
                peer.visible = true
                other.playingSource = true
                break
            case 5:
                if (!review.matches(peer, review.alternate, review.secondColor) ||
                    !review.matches(other, review.alternate, review.secondColor))
                    return review.fail("returning consumers failed to share the current sampler")
                peer.artwork = ""
                other.visible = false
                break
            case 6:
                if (!review.detached(peer) || !review.detached(other) ||
                    !review.matches(card, review.alternate, review.secondColor))
                    return review.fail("clearing a URL affected the remaining consumer")
                owner.active = false
                break
            case 7:
                if (card || review.alternate) return
                peer.artwork = review.mountain
                break
            case 8:
                if (!peer.tinted) return
                if (!review.matches(peer, peer.probe, review.firstColor))
                    return review.fail("photo did not reload after final release")
                stop()
                console.log("PALETTE_SHARING_OK")
                Qt.quit()
                return
            }
            console.log("PALETTE_STAGE", ++review.stage)
        }
    }
}
"""


@unittest.skipUnless(SOURCE and QS and SWAY, "requires compiled shell and private compositor")
class PaletteSharing(unittest.TestCase):
    def test_shared_sampler_lifetime(self):
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory)
            app = home / "app"
            app.mkdir()
            for item in Path(SOURCE).iterdir():
                if item.name != "shell.qml":
                    (app / item.name).symlink_to(item)
            (app / "shell.qml").write_text(SCENE)
            log = home / "qs.log"
            with PrivateScreen(home) as screen:
                process = screen.shell(app)
                try:
                    code = process.wait(timeout=20)
                except subprocess.TimeoutExpired:
                    self.fail(log.read_text()[-1500:])
            output = log.read_text()
            self.assertEqual(code, 0, output[-1500:])
            self.assertIn("PALETTE_SHARING_OK", output)
            self.assertNotRegex(output, "TypeError|ReferenceError|Binding loop|Unable to assign|Created graphical object|PALETTE_FAIL")
