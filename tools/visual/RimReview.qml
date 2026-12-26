import QtQuick
import Quickshell
import ReviewClock 1.0
import qs.components.glass

ShellRoot {
    id: review
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    readonly property bool light: theme === "light"
    property int step: -1
    property real progress: 0
    NumberAnimation { id: motion; target: review; property: "progress"; from: 0; to: 1; duration: 400 }
    PanelWindow {
        implicitWidth: 480
        implicitHeight: 560
        anchors { top: true; left: true }
        Rectangle {
            id: scene
            anchors.fill: parent
            color: review.light ? "#efeff4" : "#141722"
            GlassRim {
                x: 12; y: 12; width: 456; height: 136
                baseColor: review.light ? "#ccffffff" : "#cc252529"
                glowColor: "#80ffffff"
                glowEdgeBand: .014
                radius: 12 + 45 * review.progress
            }
            GlassRim {
                x: 12; y: 160; width: 220; height: 72
                baseColor: "#905882dd"
                glowColor: "#70b1dfff"
                lightDir: Qt.vector2d(0, -1)
                radius: 24
                glowEdgeBand: .01
            }
            GlassRim {
                x: 244; y: 160; width: 224; height: 72
                radius: 36; rasterScale: 2
                opacity: .35 + .65 * review.progress
            }
            Rectangle {
                x: 12; y: 244; width: 456; height: 304
                color: "black"
                Repeater {
                    model: [0, .01, .014, .04]
                    GlassRim {
                        required property int index
                        required property real modelData
                        x: 8 + 224 * (index % 2)
                        y: 8 + 150 * Math.floor(index / 2)
                        width: 216; height: 136
                        radius: 36
                        glowEdgeBand: modelData
                        baseColor: "red"
                        glowColor: "lime"
                        lightDir: index === 1 ? Qt.vector2d(0, -1) : Qt.vector2d(1, 1)
                    }
                }
            }
        }
    }
    ReviewTime {
        id: driver
        onReady: {
            if (review.step < 0) {
                review.step = 0
                motion.start()
                driver.step(0)
                return
            }
            const file = review.theme + "-" + 25 * review.step + ".png"
            if (!scene.grabToImage(frame => {
                if (!frame.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + file)) { Qt.exit(2); return }
                if (++review.step === 5) Qt.quit()
                else driver.step(100)
            })) Qt.exit(3)
        }
    }
    Component.onCompleted: driver.step(500)
}
