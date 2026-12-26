pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Quickshell
import ReviewClock 1.0
import qs.services
import qs.ui.widgets.types as Widgets

ShellRoot {
    id: review
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    readonly property var palette: ({light: theme === "light"})
    readonly property var phases: ["levels", "press", "mute", "hover", "drag", "release", "break", "offline", "reset"]
    readonly property var intervals: [125, 45, 45, 55, 105, 75, 125, 125, 125]
    property int phase: -1
    property int frame: 0
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }
    TestCase { id: pointer; when: false; name: "MeterPointer" }
    PanelWindow {
        implicitWidth: 1056
        implicitHeight: 696
        anchors { top: true; left: true }
        Rectangle {
            id: scene
            anchors.fill: parent
            color: review.palette.light ? "#eeeff3" : "#242528"
            Repeater {
                id: groups
                model: ["s", "m", "l"]
                Item {
                    id: row
                    required property int index
                    required property string modelData
                    property alias battery: battery
                    property alias volume: volume
                    property alias timerWidget: focusTimer
                    y: [8, 178, 348][index]
                    width: index === 0 ? 158 : 338
                    height: index === 2 ? 338 : 158
                    Widgets.BatteryWidget { id: battery; x: 8; width: row.width; height: row.height; size: row.modelData; look: review.palette }
                    Widgets.VolumeWidget { id: volume; x: 360; width: row.width; height: row.height; size: row.modelData; look: review.palette }
                    Widgets.FocusWidget { id: focusTimer; x: 712; width: row.width; height: row.height; size: row.modelData; look: review.palette }
                }
            }
        }
    }
    function next() {
        frame = 0
        const audio = ResourcesState.speakers.audio
        const device = ResourcesState.displayDevice
        const medium = groups.itemAt(1)
        const focusTimer = medium.timerWidget
        switch (phases[++phase]) {
        case "levels":
            if (ResourcesState.watchers !== 3 || ResourcesState.topMemoryWatchers !== 1) return Qt.exit(4)
            device.percentage = 0.12
            ResourcesState.cpuPercent = 86
            ResourcesState.memoryPercent = 75
            PomodoroState.remainingMs = 120000
            audio.volume = 0.85
            break
        case "press": pointer.mousePress(medium.volume, 34, 34); break
        case "mute":
            pointer.mouseRelease(medium.volume, 34, 34)
            if (!audio.muted) return Qt.exit(5)
            break
        case "hover": pointer.mouseMove(medium.volume, 95, 112); break
        case "drag":
            pointer.mousePress(medium.volume, 95, 112)
            pointer.mouseMove(medium.volume, 245, 112)
            if (audio.muted || audio.volume < 0.7) return Qt.exit(6)
            break
        case "release": pointer.mouseRelease(medium.volume, 245, 112); break
        case "break":
            pointer.mouseClick(focusTimer, 158, 93)
            pointer.mouseClick(focusTimer, 205, 93)
            if (!PomodoroState.running || PomodoroState.phase !== "break") return Qt.exit(7)
            device.percentage = 0.28
            ResourcesState.onBattery = false
            ResourcesState.speakers.description = ""
            break
        case "offline":
            device.isLaptopBattery = false
            ResourcesState.connected = false
            ResourcesState.topMemory = []
            break
        case "reset":
            pointer.mouseClick(focusTimer, 251, 93)
            if (PomodoroState.running || PomodoroState.remainingMs !== 300000) return Qt.exit(8)
            ResourcesState.connected = true
            audio.volume = 1.25
            device.isLaptopBattery = true
            device.timeToFull = 0
            break
        default:
            groups.itemAt(2).battery.isSnapshot = true
            if (ResourcesState.watchers !== 2 || ResourcesState.topMemoryWatchers !== 0) return Qt.exit(9)
            scene.visible = false
            Qt.exit(ResourcesState.watchers === 0 ? 0 : 10)
            return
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
                else review.next()
            })) Qt.exit(3)
        }
    }
    Component.onCompleted: driver.step(750)
}
