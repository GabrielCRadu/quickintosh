"""Check the cover in scene coordinates, including a drag and an absent image."""
import os
from pathlib import Path
import tempfile
import unittest

import test_qml_interface as qml

ROOT = Path(os.getenv("QUICKINTOSH_TEST_SOURCE", Path(__file__).resolve().parents[1] / "shell/src"))


@unittest.skipUnless(qml.QS, "requires Quickshell")
class TrackHeader(unittest.TestCase):
    def test_cover_and_metadata(self):
        with tempfile.TemporaryDirectory() as directory:
            (Path(directory) / "island-shelf").symlink_to(ROOT / "island-shelf", target_is_directory=True)
            (Path(directory) / "lock").symlink_to(ROOT / "ui/lockscreen/mac", target_is_directory=True)
            output = qml.Interface.run_qml(self, directory, '''import QtQuick
import QtTest
import Quickshell
import qs.lock as Lock
Scope {
    TestCase { id: pointer; name: "CoverPointer"; when: false }
    Window {
        visible: true
        width: 800
        height: 900
        Item {
            id: scene
            anchors.fill: parent
            Item {
                id: dockItem
                x: 140
                y: 560
                width: 372
                height: 150
                Lock.AlbumTransition { id: images; primary: true; url: "" }
                Lock.TrackHeader {
                    id: header
                    card: dockItem
                    album: images
                    family: "Sans"
                    unit: 1
                    expansion: 0
                    centered: expansion === 1
                    player: ({trackTitle: "A", identity: "B"})
                    pattern: 0
                    property int taps: 0
                    onToggleArtwork: ++taps
                }
            }
        }
    }
    Timer {
        interval: 180
        running: true
        repeat: true
        property int phase: 0
        onTriggered: {
            const tile = scene.children.find(item => item !== dockItem && item.z === dockItem.z + 1)
            if (!tile || tile.width !== tile.height) { Qt.exit(1); return }
            if (phase === 0) {
                if (tile.x !== 156 || tile.y !== 576 || tile.width !== 58 ||
                    header.timelineY !== 88 || tile.decoded) { Qt.exit(2); return }
                pointer.mouseClick(scene, 185, 605)
                if (header.taps !== 1) { Qt.exit(3); return }
                dockItem.scale = 0.93
                dockItem.y -= 50
                header.expansion = 0.5
            } else if (phase === 1) {
                if (tile.x !== 148 || tile.y !== 320 || tile.width !== 215) { Qt.exit(4); return }
                header.expansion = 1
            } else if (phase === 2) {
                if (tile.x !== 140 || tile.y !== 114 || tile.width !== 372) { Qt.exit(5); return }
                pointer.mouseClick(scene, 326, 300)
                if (header.taps !== 2) { Qt.exit(6); return }
                dockItem.visible = false
                if (tile.visible) { Qt.exit(7); return }
                console.log("HEADER_OK")
                Qt.quit()
            }
            ++phase
        }
    }
}''')
            self.assertIn("HEADER_OK", output)
            self.assertNotRegex(output, "TypeError|ReferenceError|Binding loop")
