import QtQuick
import Quickshell
import ReviewClock 1.0
import qs.services
import qs.ui.desktop

ShellRoot {
    id: review
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    property int frame: -1
    property int waits: 0
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }

    PanelWindow {
        implicitWidth: 480
        implicitHeight: 560
        anchors { top: true; left: true }
        Rectangle {
            id: scene
            anchors.fill: parent
            color: review.theme === "light" ? "#eeeeef" : "#19191a"
            DesktopIcon {
                id: icon
                fileName: "QI Launch.desktop"
                filePath: DesktopFiles.dir + "/" + fileName
                fileIsDir: false
                cellX: 36
                cellY: 64
                cellWidth: 128
                cellHeight: 140
            }
        }
    }
    ReviewTime {
        id: driver
        onReady: {
            if (review.frame < 0) {
                if (!String(DesktopFiles.launcherIcons[icon.fileName]).endsWith("/launchpad.png")
                        || icon.children[1].status !== Image.Ready
                        || !/\/launch( |%20)?pad\.png$/i.test(String(icon.children[1].source))) {
                    if (++review.waits > 120) return Qt.exit(5)
                    return driver.step(10)
                }
                if (ShellMotion.duration(220) !== 220) return Qt.exit(4)
                DesktopFiles.selection = [icon.filePath]
                icon.cellX = 304
                icon.cellY = 356
                review.frame = 0
                return driver.step(0)
            }
            const name = review.theme + "-" + review.frame * 25 + ".png"
            if (!scene.grabToImage(result => {
                if (!result.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + name)) return Qt.exit(2)
                if (++review.frame === 5) Qt.quit()
                else driver.step(55)
            })) Qt.exit(3)
        }
    }
    Component.onCompleted: {
        Theme.setMode(theme)
        driver.step(800)
    }
}
