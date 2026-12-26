"""Exercise the packaged Wi-Fi rows using an in-memory network service."""
import os
from pathlib import Path
import tempfile
import unittest

from private_screen import QS, SWAY, PrivateScreen

SOURCE = os.environ.get("QUICKINTOSH_TEST_SOURCE")

NETWORK = """pragma Singleton
import QtQuick
QtObject {
    property bool busy: false
    property bool wifiEnabled: true
    property var active: null
    property var networks: []
    property var networksKnown: []
    property string last: ""
    signal passwordRequired(string ssid)
    signal connectionFailed(string ssid, string reason, string message)
    function failureMessage(name) { return "" }
    function connectToNetwork(name, key) { last = "join/" + name + "/" + key }
    function forgetNetwork(name) { last = "forget/" + name }
    function disconnectFromNetwork() { last = "leave" }
}
"""

SCENE = """import QtQuick
import Quickshell
import qs.components
import qs.services
Scope {
    id: test
    property var service: NetworkManager
    property var guest: ({ssid: "__proto__", strength: 25, isSecure: true, active: false})
    property var office: ({ssid: "Office", strength: 79, isSecure: true, active: false})
    Item {
        width: 420
        height: 500
        WifiActions { id: wifi }
        WifiNetworkRow { id: row; width: 360; actions: wifi; point: test.guest }
        WifiNetworkRow { id: compact; width: 360; panel: true; actions: wifi; point: test.guest }
    }
    function password(item) {
        if (item.echoMode === TextInput.Password) return item
        for (const child of item.children) {
            const found = password(child)
            if (found) return found
        }
        return null
    }
    Timer {
        interval: 30
        running: true
        onTriggered: {
            const svc = test.service
            svc.networks = [test.office, test.guest]
            svc.networksKnown = [test.office]
            if (wifi.nearby[0] !== test.guest || wifi.saved[0] !== test.office) return Qt.exit(10)
            if (test.password(row) || row.implicitHeight !== 44) return Qt.exit(11)
            wifi.showFor(test.guest, Qt.point(8, 18))
            if (wifi.removable || wifi.pointerY !== 18) return Qt.exit(12)
            wifi.choose(0)
            if (wifi.selected || !row.editing || !compact.editing || svc.last) return Qt.exit(13)
            const field = test.password(row)
            field.text = "sample"
            field.accepted()
            if (svc.last !== "join/__proto__/sample" || row.editing) return Qt.exit(14)
            svc.passwordRequired(test.guest.ssid)
            if (!row.retry || compact.implicitHeight !== 112 || test.password(row).text) return Qt.exit(15)
            wifi.activate(test.guest)
            if (wifi.interacting) return Qt.exit(16)
            wifi.activate(test.office)
            if (svc.last !== "join/Office/") return Qt.exit(17)
            wifi.showFor(test.office, Qt.point(10, 12))
            wifi.choose(1)
            if (svc.last !== "forget/Office") return Qt.exit(18)
            svc.active = {ssid: test.guest.ssid, active: true}
            if (wifi.rejected.has(test.guest.ssid)) return Qt.exit(19)
            wifi.activate(svc.active)
            if (svc.last !== "leave") return Qt.exit(20)
            svc.busy = true
            wifi.activate(test.office)
            if (svc.last !== "leave") return Qt.exit(21)
            svc.busy = false
            wifi.activate(test.guest)
            svc.wifiEnabled = false
            if (wifi.interacting || row.editing || test.password(row)) return Qt.exit(22)
            console.log("WIFI_ACTIONS_OK")
            Qt.quit()
        }
    }
}
"""


@unittest.skipUnless(SOURCE and QS and SWAY,
                     "Requires the packaged shell and private desktop")
class WifiActions(unittest.TestCase):
    def run_scene(self, root):
        directory = root.parent
        extra = {}
        if os.getenv("QUICKINTOSH_TEST_DRM"):
            extra.update(WLR_RENDERER="gles2", WLR_RENDER_DRM_DEVICE=os.environ["QUICKINTOSH_TEST_DRM"],
                         LIBGL_ALWAYS_SOFTWARE="0")
        with PrivateScreen(directory, extra=extra) as screen:
            code = screen.shell(root).wait(timeout=12)
        output = (Path(directory) / "qs.log").read_text()
        self.assertEqual(code, 0, output)
        return output

    def test_rows_and_menu(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "app"
            root.mkdir()
            for item in Path(SOURCE).iterdir():
                if item.name not in ("services", "shell.qml"):
                    (root / item.name).symlink_to(item)
            services = root / "services"
            services.mkdir()
            for item in (Path(SOURCE) / "services").iterdir():
                if item.name != "NetworkManager.qml":
                    (services / item.name).symlink_to(item)
            (services / "NetworkManager.qml").write_text(NETWORK)
            (root / "shell.qml").write_text(SCENE)
            output = self.run_scene(root)
            self.assertIn("WIFI_ACTIONS_OK", output)
            self.assertNotRegex(output, "TypeError|ReferenceError|Binding loop|Unable to assign")

    def test_manual_join_in_preview(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "app"
            root.mkdir()
            for item in Path(SOURCE).iterdir():
                if item.name != "shell.qml":
                    (root / item.name).symlink_to(item)
            (root / "shell.qml").write_text("""import QtQuick
import Quickshell
import qs.services
import qs.ui.settings.pages as SettingsViews
Scope {
    SettingsViews.WifiPage { id: page; width: 600; height: 720 }
    Timer {
        interval: 120
        running: true
        onTriggered: {
            NetworkManager.preview = "idle"
            page.openManualJoin()
            page.submitManualJoin("")
            if (!page._manualError || !page._manualJoinOpen) return Qt.exit(10)
            page._manualSSID = "Visitantes"
            page.submitManualJoin("fixture")
            if (page._manualJoinOpen || NetworkManager.preview !== "Visitantes") return Qt.exit(11)
            page.openManualJoin()
            if (page._manualSSID || page._manualError) return Qt.exit(12)
            page.closeManualJoin()
            console.log("MANUAL_JOIN_OK")
            Qt.quit()
        }
    }
}
""")
            output = self.run_scene(root)
            self.assertIn("MANUAL_JOIN_OK", output)
            self.assertNotRegex(output, "TypeError|ReferenceError|Binding loop|Unable to assign")
