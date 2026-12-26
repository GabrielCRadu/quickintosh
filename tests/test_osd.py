"""Exercise packaged indicators with fake devices on a private Wayland display."""
import os
from pathlib import Path
import tempfile
import unittest

from private_screen import PrivateScreen, QS, SWAY

SOURCE = os.environ.get("QUICKINTOSH_TEST_SOURCE")
SCENE = """import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.ui.osd
import qs.services
ShellRoot {
    id: review
    OSD { id: meter; batteryShowing: power.isShowing }
    BatteryOSD { id: power }
    BTBatteryPopup { id: accessory; deviceName: "Test"; pct: 24; xPos: 152 }
    QtObject {
        id: pack
        property bool isLaptopBattery: true
        property real percentage: 0.6
        property int state: UPowerDeviceState.Discharging
    }
    function check(result, label) {
        if (!result) { console.error("FAILED", label); Qt.exit(2) }
    }
    Timer {
        property int stage: 0
        interval: 300
        repeat: true
        running: true
        onTriggered: {
            switch (++stage) {
            case 1:
                ShellConfig.options.topbar.notchVisible = false
                power.devices = [pack]
                pack.percentage = 0.2
                meter.brtValue = 0.7
                check(!meter._visible && !power.isShowing, "startup")
                power._ready = true
                power.devices = []
                check(!power.laptop, "unplug")
                pack.percentage = 0.15
                check(!power.isShowing, "disconnected signal")
                power.devices = [pack]
                pack.percentage = 0.1
                check(power.isShowing && power.percent === 10, "threshold")
                power.dismiss()
                pack.percentage = 0.104
                check(!power.isShowing, "duplicate")
                pack.percentage = 0.14
                pack.percentage = 0.1
                check(power.isShowing, "rearmed")
                accessory.toggle()
                accessory.dismiss()
                accessory.toggle()
                break
            case 2:
                check(power.loaded && accessory.loaded, "reopened")
                pack.state = UPowerDeviceState.Charging
                check(power.plugged, "charging")
                power.dismiss()
                pack.percentage = 0.79
                check(!power.isShowing, "below threshold")
                pack.percentage = 0.8
                check(power.isShowing, "charge threshold")
                power.dismiss()
                accessory.dismiss()
                break
            case 3:
                check(!power.loaded && !accessory.loaded, "release")
                break
            case 5:
                meter.blocked = true
                meter.brtValue = 0.6
                check(!meter._visible, "blocked")
                meter.blocked = false
                meter.brtValue = 0.3
                check(meter._visible && meter.liveValue === 0.3, "display")
                meter.blocked = true
                check(!meter._visible, "hide")
                meter.blocked = false
                meter.brtValue = 0.4
                break
            case 14:
                check(!meter._visible, "timeout")
                console.log("INDICATORS_OK")
                Qt.quit()
            }
        }
    }
}
"""


@unittest.skipUnless(SOURCE and QS and SWAY, "requires packaged shell and Sway")
class Indicators(unittest.TestCase):
    def test_signals_and_lifetime(self):
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory)
            app = home / "app"
            source = Path(SOURCE)
            for branch in ("ui", "osd", None):
                app.mkdir()
                for item in source.iterdir():
                    if item.name in (branch, "shell.qml"):
                        continue
                    path = app / item.name
                    if item.name in ("BatteryOSD.qml", "BTBatteryPopup.qml"):
                        text = item.read_text().replace("id: root", "id: root\n    readonly property bool loaded: !!_panelLoader.item", 1)
                        if item.name == "BatteryOSD.qml":
                            text = text.replace("UPower.devices.values", "root.devices").replace(
                                "id: root", "id: root\n    property var devices: []", 1)
                        path.write_text(text)
                    else:
                        path.symlink_to(item)
                if branch:
                    app, source = app / branch, source / branch
            app = home / "app"
            (app / "shell.qml").write_text(SCENE)
            extra = {}
            if os.getenv("QUICKINTOSH_TEST_DRM"):
                extra.update(WLR_RENDERER="gles2", WLR_RENDER_DRM_DEVICE=os.environ["QUICKINTOSH_TEST_DRM"],
                             LIBGL_ALWAYS_SOFTWARE="0")
            with PrivateScreen(home, extra=extra) as screen:
                code = screen.shell(app).wait(timeout=15)
            log = (home / "qs.log").read_text()
            self.assertEqual(code, 0, log[-1400:])
            self.assertIn("INDICATORS_OK", log)
            self.assertNotRegex(log, "FAILED|TypeError|ReferenceError|Binding loop|Unable to assign")

    def test_no_battery_idle(self):
        # Instrument enumeration itself. No fake timer or physical UPower bus is needed.
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory)
            for item in Path(SOURCE).iterdir():
                if item.name != "shell.qml":
                    (app / item.name).symlink_to(item)
            (app / "qmldir").unlink()
            (app / "qmldir").write_text((Path(SOURCE) / "qmldir").read_text() + "\nProbe Probe.qml\n")
            source = (Path(SOURCE) / "ui/osd/BatteryOSD.qml").read_text()
            self.assertEqual(source.count("UPower.devices.values"), 1)
            source = source.replace("UPower.devices.values", "root.enumerateDevices()")
            source = source.replace("id: root", """id: root
    function enumerateDevices() {
        console.log("ENUMERATED")
        return []
    }
""", 1)
            (app / "Probe.qml").write_text("import qs.ui.osd\n" + source)
            (app / "shell.qml").write_text("""import QtQuick
import Quickshell
ShellRoot {
    Probe {}
    Timer { running: true; interval: 2350; onTriggered: Qt.quit() }
}
""")
            with PrivateScreen(app) as screen:
                code = screen.shell(app).wait(timeout=10)
            log = (app / "qs.log").read_text()
            self.assertEqual(code, 0, log[-800:])
            count = log.count("ENUMERATED")
            print("Device enumerations in 2350 ms", count)
            self.assertEqual(count, 1)
