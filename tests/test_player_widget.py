"""Exercise the three media layouts without a live MPRIS service."""
import os
from pathlib import Path
import tempfile
import unittest

import test_qml_interface as qml

SOURCE = Path(os.getenv("QUICKINTOSH_TEST_SOURCE", Path(__file__).resolve().parents[1] / "shell/src"))
FIXTURES = Path(__file__).resolve().parents[1] / "tools/visual"


@unittest.skipUnless(qml.QS, "requires Quickshell")
class PlayerWidget(unittest.TestCase):
    def test_transport_and_subscription_lifetime(self):
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory)
            for name in ("components", "ui", "assets", "island-shelf"):
                (app / name).symlink_to(SOURCE / name, target_is_directory=True)
            services = app / "services"
            services.mkdir()
            for name, fixture in [("MprisState", "WidgetPlayer"), ("LyricsState", "WidgetCaptions")]:
                (services / (name + ".qml")).write_bytes((FIXTURES / (fixture + ".qml")).read_bytes())
            for name, body in [("RenderingState", "property bool shadows: true; property bool ambientAnimations: true"),
                               ("ShellMotion", "function duration(value) { return value }"),
                               ("I18n", "function tr(text) { return text }")]:
                (services / (name + ".qml")).write_text("pragma Singleton\nimport QtQuick\nQtObject {" + body + "}")
            (services / "qmldir").write_text("".join(
                f"singleton {path.stem} {path.name}\n" for path in services.glob("*.qml")))
            output = qml.Interface.run_qml(self, directory, '''import QtQuick
import QtTest
import Quickshell
import qs.services
import qs.components as Controls
import qs.ui.widgets.types as Widgets
Scope {
    TestCase { id: mouse; name: "WidgetControls"; when: false }
    Window {
        id: host
        visible: true
        width: 446
        height: 446
        Loader {
            id: slot
            sourceComponent: Widgets.MediaWidget {
                size: "m"
                width: size === "s" ? 202 : 446
                height: size === "l" ? 446 : 202
                look: ({light: false, glass: false, rim: "transparent"})
            }
        }
    }
    function checkCover(card, ready) {
        const art = card.children.find(item => item instanceof Controls.PlayerArt)
        const placeholder = art?.children.find(item => item instanceof Loader)
        if (!art || art.hasPhoto !== ready || !placeholder || !!placeholder.item === ready) {
            console.log("Cover mismatch", ready, art, placeholder)
            Qt.exit(13)
        }
    }
    Timer {
        property int tick: 0
        interval: 180
        repeat: true
        running: true
        function counts(position, captions) {
            if (MprisState.listeners !== position || LyricsState.listeners !== captions) {
                console.log("subscriptions", tick, MprisState.listeners, LyricsState.listeners)
                Qt.exit(12)
            }
        }
        onTriggered: {
            const card = slot.item
            switch (++tick) {
            case 1:
                counts(1, 0)
                checkCover(card, false)
                MprisState.artUrl = Qt.resolvedUrl("island-shelf/icons/review/music.png")
                MprisState.hasPlayer = true
                mouse.mouseClick(card, 223, 158)
                mouse.mouseClick(card, 47, 158)
                mouse.mouseClick(card, 399, 158)
                mouse.mouseClick(card, 312, 158)
                if (!MprisState.isPlaying || !MprisState.shuffle || !MprisState.loopTrack || MprisState.skips !== 1)
                    { Qt.exit(2); return }
                mouse.mouseClick(card, 134, 158)
                mouse.mouseClick(card, 404, 37)
                counts(1, 1)
                if (MprisState.skips !== 0 || !card.lyricsOn) { Qt.exit(3); return }
                break
            case 2:
                checkCover(card, true)
                MprisState.artUrl = ""
                mouse.mousePress(card, 123, 106)
                mouse.mouseMove(card, 480, 106)
                mouse.mouseRelease(card, 480, 106)
                if (MprisState.position !== 300) { Qt.exit(4); return }
                MprisState.canSeek = false
                mouse.mouseClick(card, 123, 106)
                if (MprisState.position !== 300) { Qt.exit(5); return }
                card.size = "s"
                break
            case 3:
                checkCover(card, false)
                counts(1, 0)
                mouse.mouseClick(card, 156, 46)
                if (MprisState.isPlaying) { Qt.exit(6); return }
                card.size = "l"
                break
            case 4:
                counts(1, 1)
                card.isSnapshot = true
                counts(0, 0)
                card.isSnapshot = false
                host.contentItem.opacity = 0
                break
            case 5:
                counts(0, 0)
                host.contentItem.opacity = 1
                counts(1, 1)
                card.visible = false
                counts(0, 0)
                card.visible = true
                host.visible = false
                break
            case 6:
                counts(0, 0)
                host.visible = true
                break
            case 7:
                counts(1, 1)
                slot.active = false
                break
            case 8:
                counts(0, 0)
                console.log("WIDGET_OK")
                Qt.quit()
            }
        }
    }
}''')
            self.assertIn("WIDGET_OK", output)
            self.assertNotRegex(output, "TypeError|ReferenceError|Binding loop|subscriptions|Cover mismatch|Cannot open")
