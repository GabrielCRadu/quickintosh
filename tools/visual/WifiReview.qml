import QtQuick
import Quickshell
import ReviewClock 1.0
import qs.services
import qs.ui.settings.pages as SettingsPages
import qs.ui.topbar.statusarea.controlcenter.panels as ControlsPage

ShellRoot {
    id: review
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    readonly property var steps: [0, 63, 125, 188, 250]
    property int phase: -1
    property int frame: 0
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }

    PanelWindow {
        implicitWidth: 1080
        implicitHeight: 720
        anchors { top: true; left: true }
        Rectangle {
            id: scene
            anchors.fill: parent
            color: review.theme === "light" ? "#fafafa" : "#1c1c1e"
            ControlsPage.CCWifiPanel { width: 360; x: 60; anchors.verticalCenter: parent.verticalCenter; opened: true }
            SettingsPages.WifiPage { x: 480; width: 600; height: scene.height }
        }
    }
    function advance() {
        if (phase < 0) {
            phase = 0
            NetworkManager.preview = "Casa_5G"
            driver.step(0)
            return
        }
        const manager = NetworkManager
        if (manager.networks.length !== [4, 4, 4, 0][phase]
                || (manager.active?.ssid || "") !== ["Casa_5G", "Visitantes", "", ""][phase]
                || Theme.mode !== theme) { Qt.exit(5); return }
        const name = theme + "-" + ["on", "switch", "idle", "off"][phase] + "-" + frame * 25 + ".png"
        if (!scene.grabToImage(result => {
            if (!result.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + name)) { Qt.exit(2); return }
            if (++frame < steps.length) {
                driver.step(steps[frame] - steps[frame - 1])
            } else if (++phase === 4) Qt.quit()
            else {
                frame = 0
                manager.preview = ["", "Visitantes", "idle", "off"][phase]
                driver.step(0)
            }
        })) Qt.exit(3)
    }
    ReviewTime { id: driver; onReady: review.advance() }
    Component.onCompleted: {
        ShellConfig.options.appearance.mode = theme
        NetworkManager.preview = "off"
        driver.step(1200)
    }
}
