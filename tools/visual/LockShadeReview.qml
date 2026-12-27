import QtQuick
import Quickshell
import ReviewClock 1.0
import qs.services

ShellRoot {
    id: root
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    readonly property bool reduceMotion: false
    property int frame: -1
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }

    PanelWindow {
        implicitWidth: 480
        implicitHeight: 560
        anchors { top: true; left: true }

        Rectangle {
            id: scene
            anchors.fill: parent
            color: Theme.isLight ? "#f1f3f5" : "#191c20"

            // BACKGROUND_START
            // The left half samples the shade on white. The right half checks
            // its effect on a colored wallpaper without reading a user's files.
            Rectangle { anchors.fill: parent; color: "white" }
            Rectangle {
                anchors.right: parent.right
                width: parent.width / 2
                height: parent.height
                color: Theme.isLight ? "#8bc9e8" : "#485188"
            }
            // BACKGROUND_END
        }
    }

    ReviewTime {
        id: clock
        onReady: {
            if (root.frame < 0) {
                if (Theme.mode !== root.theme || background.opacity !== 0) { Qt.exit(4); return }
                root.frame = 0
                background.opacity = 1
                clock.step(0)
                return
            }
            const expected = 1 - Math.pow(1 - root.frame / 4, 3)
            if (Math.abs(background.opacity - expected) > 0.0001) { Qt.exit(5); return }
            const name = root.theme + "-" + root.frame * 25 + ".png"
            if (!scene.grabToImage(image => {
                if (!image.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + name)) { Qt.exit(2); return }
                if (++root.frame === 5) Qt.quit()
                else clock.step(50)
            })) Qt.exit(3)
        }
    }
    Component.onCompleted: {
        ShellConfig.options.appearance.mode = theme
        clock.step(500)
    }
}
