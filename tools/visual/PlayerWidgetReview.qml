import QtQuick
import QtTest
import Quickshell
import ReviewClock 1.0
import qs.services
import qs.ui.widgets.types as Widgets

ShellRoot {
    id: review
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    readonly property bool light: theme === "light"
    readonly property var phases: ["idle", "play", "captions", "return", "seek"]
    property int phase: 0
    property int sample: 0
    property int waits: 0
    function paletteReady(item) {
        if (item.tinted !== undefined && item.sample !== undefined) return item.tinted
        return Array.from(item.children).some(child => paletteReady(child))
    }
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }
    TestCase { id: pointer; name: "WidgetPointer"; when: false }
    component Card: Widgets.MediaWidget {
        look: ({light: review.light, glass: false, rim: "#33445566"})
        width: size === "s" ? 202 : 446
        height: size === "l" ? 446 : 202
    }
    PanelWindow {
        implicitWidth: 700
        implicitHeight: 692
        anchors { top: true; left: true }
        Rectangle {
            id: root
            anchors.fill: parent
            color: review.light ? "#eeeeef" : "#19191a"
            Card { id: small; x: 12; y: 12; size: "s" }
            Card { id: medium; x: 232; y: 12; size: "m" }
            Card { id: large; x: 12; y: 232; size: "l" }
        }
    }
    function capture() {
        const mode = phases[phase]
        const file = theme + "-" + mode + "-" + sample * 25 + ".png"
        if (!root.grabToImage(frame => {
            if (!frame.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + file)) { Qt.exit(2); return }
            if (phase > 0 && phase < 4 && ++sample < 5) {
                driver.step(phase === 1 ? 85 : 60)
                return
            }
            sample = 0
            if (++phase === phases.length) { Qt.quit(); return }
            if (phase === 1) {
                MprisState.hasPlayer = true
                MprisState.artUrl = Qt.resolvedUrl("assets/wallpapers/daniel-leone.jpg")
                phase = -4
                driver.step(400)
                return
            }
            if (phase === 4) {
                pointer.mouseClick(medium, 323, 106)
                if (Math.abs(MprisState.position - 225) > 1) { Qt.exit(4); return }
                driver.step(1100)
                return
            }
            medium.lyricsOn = large.lyricsOn = phase === 2
            driver.step(0)
        })) Qt.exit(3)
    }
    ReviewTime {
        id: driver
        onReady: {
            // Image decoding runs on wall time, independently of ReviewTime.
            if (review.phase === -4 && ![small, medium, large].every(card => review.paletteReady(card))) {
                if (++review.waits > 90) return Qt.exit(5)
                return driver.step(0)
            }
            if (review.phase < -1) {
                ++review.phase
                driver.step(500)
            } else if (review.phase === -1) {
                review.phase = 1
                MprisState.isPlaying = true
                driver.step(0)
            } else review.capture()
        }
    }
    Component.onCompleted: driver.step(1600)
}
