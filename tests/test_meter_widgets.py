"""Exercise the installed meter widgets in an isolated window with synthetic values."""
import os
from pathlib import Path
import sys
import tempfile
import unittest

from private_screen import PrivateScreen, QS, SWAY

SOURCE = os.environ.get("QUICKINTOSH_TEST_SOURCE")
VISUAL = Path(__file__).resolve().parents[1] / "tools/visual"

SCENE = """import QtQuick
import Quickshell
import qs.services
import qs.ui.widgets.types as Widgets

ShellRoot {
    id: shell
    PanelWindow {
        id: window
        implicitWidth: 750
        implicitHeight: 550
        Widgets.BatteryWidget { id: battery; size: "l"; width: 338; height: 338 }
        Widgets.BatteryWidget { id: bars; size: "m"; width: 338; height: 158; y: 350 }
        Widgets.VolumeWidget { id: volume; size: "m"; width: 338; height: 158; x: 350 }
        Widgets.FocusWidget { id: timer; size: "m"; width: 338; height: 158; x: 350; y: 170 }
    }
    function rings(item) {
        let found = item.lineWidth !== undefined && item.percent !== undefined && item.visible ? [item] : []
        for (const child of item.children) found = found.concat(rings(child))
        return found
    }
    Timer {
        interval: 500
        running: true
        onTriggered: {
            const state = ResourcesState
            if (state.watchers !== 2 || state.topMemoryWatchers !== 1) return Qt.exit(2)
            for (let batch = 0; batch <= 6; ++batch) {
                const start = Date.now()
                for (let i = 0; i < 120; ++i) {
                    state.cpuPercent = i % 101
                    state.displayDevice.percentage = (i % 91) / 100
                    state.speakers.audio.volume = (i % 100) / 100
                    PomodoroState.remainingMs = i * 1000
                }
                console.log("METER_MS", Date.now() - start)
            }
            const audio = state.speakers.audio
            volume.toggleMute()
            if (!audio.muted) return Qt.exit(3)
            volume.setLevel(1.5)
            if (audio.volume !== 1 || audio.muted) return Qt.exit(4)
            volume.setLevel(-0.2)
            if (audio.volume !== 0) return Qt.exit(5)
            state.connected = false
            volume.toggleMute()
            volume.setLevel(0.5)
            if (audio.muted || audio.volume !== 0) return Qt.exit(6)
            // New rings start empty, which flickers. The same ones must follow the readings.
            const rings = shell.rings(battery)
            state.cpuPercent = 37
            const later = shell.rings(battery)
            if (rings.length !== 4 || later.some((ring, i) => ring !== rings[i]) || rings[1].percent !== 37) return Qt.exit(11)
            battery.size = "s"
            if (state.watchers !== 2 || state.topMemoryWatchers !== 0) return Qt.exit(7)
            battery.size = "l"
            for (let i = 0; i < 30; ++i) {
                battery.visible = false; bars.visible = false
                if (state.watchers || state.topMemoryWatchers) return Qt.exit(8)
                battery.visible = true; bars.visible = true
                if (state.watchers !== 2 || state.topMemoryWatchers !== 1) return Qt.exit(9)
            }
            battery.isSnapshot = true
            bars.visible = false
            Qt.exit(state.watchers || state.topMemoryWatchers ? 10 : 0)
        }
    }
}
"""


@unittest.skipUnless(SOURCE and QS and SWAY, "requires compiled shell and private compositor")
class MeterWidgets(unittest.TestCase):
    def test_interaction_and_sampling(self):
        sys.path.insert(0, str(VISUAL))
        try:
            from meter_fixture import prepare
            from review_clocks import fixture_directory
        finally:
            sys.path.pop(0)
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory)
            source = Path(SOURCE)
            app = home / "app"
            app.mkdir()
            for item in source.iterdir():
                if item.name not in ("ui", "services", "shell.qml"):
                    (app / item.name).symlink_to(item)
            prepare(source, app, fixture_directory)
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
            timings = [int(line.split()[-1]) for line in log.splitlines() if "METER_MS " in line]
            self.assertEqual(len(timings), 7)
            print("120 meter updates (ms)", timings[1:])
