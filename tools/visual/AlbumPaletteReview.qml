import QtQuick
import Quickshell
import ReviewClock 1.0
import qs.services
import qs.ui.widgets.types as Widgets

ShellRoot {
    id: review
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    readonly property var phases: ["load", "replace", "clear"]
    readonly property url first: Qt.resolvedUrl("assets/wallpapers/daniel-leone.jpg")
    readonly property url second: Qt.resolvedUrl("assets/wallpapers/jonatan.jpg")
    property url cover: ""
    property int phase: -1
    property int frame: 0
    property int waits: 0
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }

    component Face: Widgets.AlbumPalette {
        artwork: review.cover
        playingSource: true
        dark: review.theme === "dark"
        border.color: "#33445566"
    }

    PanelWindow {
        implicitWidth: 700
        implicitHeight: 692
        anchors { top: true; left: true }
        Rectangle {
            id: scene
            anchors.fill: parent
            color: review.theme === "light" ? "#eeeeef" : "#19191a"
            Face { id: small; x: 12; y: 12; width: 202; height: 202 }
            Face { id: medium; x: 232; y: 12; width: 446; height: 202 }
            Face { id: large; x: 12; y: 232; width: 446; height: 446 }
        }
    }

    function advance() {
        if (++phase === phases.length) return Qt.quit()
        frame = 0
        waits = 0
        cover = phase === 0 ? first : phase === 1 ? second : ""
        driver.step(0)
    }

    ReviewTime {
        id: driver
        onReady: {
            if (review.phase < 0) {
                if (ShellMotion.duration(400) !== 400) return Qt.exit(4)
                return review.advance()
            }
            // Let all decoders finish without advancing the animation clock.
            const expected = review.phase !== 2
            if (small.tinted !== expected || medium.tinted !== expected || large.tinted !== expected) {
                if (review.frame || ++review.waits > 60) return Qt.exit(5)
                return driver.step(0)
            }
            const name = review.theme + "-" + review.phases[review.phase] + "-" + review.frame * 25 + ".png"
            if (!scene.grabToImage(result => {
                if (!result.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + name)) { Qt.exit(2); return }
                if (++review.frame === 5) review.advance()
                else driver.step(100)
            })) Qt.exit(3)
        }
    }
    Component.onCompleted: driver.step(800)
}
