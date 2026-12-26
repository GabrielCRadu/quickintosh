import QtQuick
import Quickshell
import ReviewClock 1.0
import qs.components

ShellRoot {
    id: review
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    property int sample: -1
    PanelWindow {
        implicitWidth: 480
        implicitHeight: 560
        anchors { top: true; left: true }
        Rectangle {
            id: scene
            anchors.fill: parent
            color: review.theme === "light" ? "#769abd" : "#172434"
            Item {
                id: panel
                anchors.fill: parent
                Repeater {
                    model: ["sun", "moon", "partly", "partlyNight", "cloud", "fog", "rain", "snow", "storm"]
                    delegate: Row {
                        id: row
                        required property int index
                        required property string modelData
                        y: 10 + index * 60
                        Repeater {
                            model: [15.3, 18, 20, 27, 36, 40]
                            delegate: Item {
                                required property real modelData
                                width: 80; height: 60
                                WeatherIconGlyph {
                                    anchors.centerIn: parent
                                    size: parent.modelData
                                    kind: row.modelData
                                }
                            }
                        }
                    }
                }
                Behavior on opacity { NumberAnimation { duration: 400 } }
            }
        }
    }
    ReviewTime {
        id: driver
        onReady: {
            if (review.sample < 0) {
                review.sample = 0
                panel.opacity = .35
                driver.step(0)
                return
            }
            const file = review.theme + "-" + review.sample * 25 + ".png"
            if (!scene.grabToImage(frame => {
                if (!frame.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + file)) { Qt.exit(2); return }
                if (++review.sample === 5) Qt.quit()
                else driver.step(100)
            })) Qt.exit(3)
        }
    }
    Component.onCompleted: driver.step(800)
}
