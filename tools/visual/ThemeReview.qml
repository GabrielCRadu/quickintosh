import QtQuick
import Quickshell
import ReviewClock 1.0
import qs.services
import qs.components
import qs.ui.topbar.statusarea.controlcenter.panels as ControlViews

ShellRoot {
    id: review
    readonly property string target: Quickshell.env("REVIEW_THEME")
    readonly property var phases: ["default", "accent", "glass", "restore"]
    readonly property var roles: ["textPrimary", "textSecondary", "textTertiary", "textQuaternary",
        "accent", "onAccent", "window", "panel", "card", "cardRim", "panelRim", "separator",
        "fillHover", "fillRow", "fillSubtle", "fillControl", "controlRim", "controlTrack",
        "scrollbar", "shadow", "glassTint", "blurSurface"]
    property int stage: -1
    property int frame: 0
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }

    PanelWindow {
        implicitWidth: 480
        implicitHeight: 560
        anchors { top: true; left: true }
        Rectangle {
            id: scene
            anchors.fill: parent
            color: Theme.window
            ControlViews.CCWifiPanel { width: 360; anchors.centerIn: parent; opened: true }
            Row {
                x: 20
                y: 16
                Repeater {
                    model: review.roles
                    Rectangle {
                        required property string modelData
                        width: 20
                        height: 24
                        color: Theme[modelData]
                    }
                }
            }
            Rectangle {
                x: 20
                y: 511
                width: 440
                height: 32
                color: Theme.accent
                CFText { anchors.centerIn: parent; color: Theme.onAccent; text: "Quickintosh" }
            }
        }
    }

    function begin() {
        frame = 0
        switch (++stage) {
        case 0:
            NetworkManager.preview = "Casa_5G"
            Theme.setMode(target)
            break
        case 1: Theme.setAccent("#cb30e0"); break
        case 2: Theme.setMode("glass"); break
        case 3:
            Theme.setAccent("")
            Theme.setMode(target)
            break
        default: Qt.quit(); return
        }
        driver.step(0)
    }

    function capture() {
        if (stage < 0) return begin()
        if (Theme.mode !== (stage === 2 ? "glass" : target) || Theme.applyToCompositor
                || NetworkManager.active?.ssid !== "Casa_5G") return Qt.exit(4)
        const file = target + "-" + phases[stage] + "-" + frame * 25 + ".png"
        if (!scene.grabToImage(result => {
            if (!result.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + file)) return Qt.exit(2)
            if (++frame === 5) begin()
            else driver.step(75)
        })) Qt.exit(3)
    }

    ReviewTime { id: driver; onReady: review.capture() }
    Component.onCompleted: {
        Theme.setMode(target === "light" ? "dark" : "light")
        driver.step(1200)
    }
}
