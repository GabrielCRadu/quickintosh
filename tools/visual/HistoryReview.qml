pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Quickshell
import Quickshell.Wayland
import ReviewClock 1.0
import qs.services
import "settingsapp" as Settings

ShellRoot {
    id: review
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    readonly property var phases: ["hover", "press", "release", "forward", "leave", "glass", "rest"]
    readonly property var intervals: [30, 20, 30, 38, 38, 28, 28]
    property int clicks: 0
    property int phase: -1
    property int frame: 0
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }
    PanelWindow {
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        implicitWidth: 280
        implicitHeight: 120
        anchors { top: true; left: true }
        Rectangle {
            id: scene
            anchors.fill: parent
            color: Theme.isLight ? "#fafafa" : "#1c1c1e"
            TestCase { id: pointer; when: false; name: "HistoryPointer" }
            Rectangle {
                id: strip
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0; color: "#225bdd" }
                    GradientStop { position: 1; color: "#d97367" }
                }
            }
            ShaderEffectSource {
                id: capture
                anchors.fill: parent
                sourceItem: strip
                hideSource: true
                visible: false
            }
            Settings.SettingsNavigation {
                id: nav
                anchors.centerIn: parent
                history: ["general", "sound", "about"]
                position: 1
                canBack: true
                canForward: true
                backdrop: capture
                onBack: ++review.clicks
            }
        }
    }
    function next() {
        frame = 0
        switch (phases[++phase]) {
        case "hover":
            if (Theme.mode !== theme || nav.width !== 74 || nav.height !== 36) return Qt.exit(4)
            pointer.mouseMove(nav, 18, 18)
            break
        case "press": pointer.mousePress(nav, 18, 18); break
        case "release":
            pointer.mouseRelease(nav, 18, 18)
            if (clicks !== 1) return Qt.exit(5)
            break
        case "forward": pointer.mouseMove(nav, 56, 18); break
        case "leave": pointer.mouseMove(scene, 12, 12); break
        case "glass": nav.scrolling = true; break
        case "rest": nav.scrolling = false; break
        default: Qt.quit(); return
        }
        driver.step(0)
    }
    ReviewTime {
        id: driver
        onReady: {
            if (review.phase < 0) { review.next(); return }
            const file = review.theme + "-" + review.phases[review.phase] + "-" + review.frame * 25 + ".png"
            if (!scene.grabToImage(result => {
                if (!result.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + file)) { Qt.exit(2); return }
                if (++review.frame < 5) driver.step(review.intervals[review.phase])
                else Qt.callLater(review.next)
            })) Qt.exit(3)
        }
    }
    Component.onCompleted: {
        ShellConfig.options.appearance.mode = theme
        driver.step(750)
    }
}
