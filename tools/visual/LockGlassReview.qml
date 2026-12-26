pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import ReviewClock 1.0
import qs.ui.lockscreen.mac as Lock

ShellRoot {
    id: review
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    readonly property bool light: theme === "light"
    property int tick: -1
    property real progress: 0
    NumberAnimation {
        id: travel
        target: review
        property: "progress"
        from: 0
        to: 1
        duration: 800
    }

    PanelWindow {
        implicitWidth: 480
        implicitHeight: 560
        anchors { top: true; left: true }
        Item {
            id: scene
            anchors.fill: parent
            Rectangle {
                id: backdrop
                anchors.fill: parent
                gradient: Gradient {
                    orientation: Gradient.Horizontal
                    GradientStop { position: 0; color: "#0c2141" }
                    GradientStop { position: 1; color: "#ffffff" }
                }
                Image {
                    anchors.fill: parent
                    source: Qt.resolvedUrl("assets/wallpapers/daniel-leone.jpg")
                    fillMode: Image.PreserveAspectCrop
                    opacity: review.light ? 0.25 : 0.9
                }
            }
            ShaderEffectSource {
                id: texture
                sourceItem: backdrop
                textureSize: Qt.size(240, 280)
                mipmap: true
                visible: false
            }
            Item {
                x: 24 + 70 * review.progress
                y: 32 + 84 * review.progress
                width: 350
                height: 150
                scale: 0.94 + review.progress * 0.1
                Lock.Glass {
                    anchors.fill: parent
                    src: texture
                    frame: backdrop
                    dark: !review.light
                    thickness: 26
                    cornerR: 28
                    tint: 0.48
                    shadowAmt: 0.55
                }
            }
            Repeater {
                model: 3
                delegate: Lock.Glass {
                    required property int index
                    x: 20 + (index === 0 ? 1 - review.progress : review.progress) * 174
                    y: 308 + 76 * index
                    width: 262
                    height: 36
                    cornerR: 18
                    thickness: 18
                    tint: 0.5
                    shadowAmt: 0.4
                    protectTextContrast: index !== 1
                    strength: index === 2 ? 0 : 1
                    frame: backdrop
                    src: texture
                }
            }
        }
    }
    ReviewTime {
        id: clock
        onReady: {
            if (review.tick < 0) {
                review.tick = 0
                travel.start()
                clock.step(0)
                return
            }
            if (review.progress !== review.tick / 4) { Qt.exit(4); return }
            const file = review.theme + "-" + review.tick * 25 + ".png"
            if (!scene.grabToImage(result => {
                if (!result.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + file)) { Qt.exit(2); return }
                if (++review.tick === 5) Qt.quit()
                else clock.step(200)
            })) Qt.exit(3)
        }
    }
    Component.onCompleted: clock.step(500)
}
