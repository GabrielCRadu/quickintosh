import QtQuick
import Quickshell
import ReviewClock 1.0
import qs.services
import qs.ui.widgets.types as Widgets

ShellRoot {
    id: review
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    readonly property var palette: ({light: theme === "light"})
    readonly property var phases: ["tick", "midnight", "events"]
    property int phase: 0
    property int sample: -1
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }
    PanelWindow {
        implicitWidth: 740
        implicitHeight: 560
        anchors { top: true; left: true }
        Rectangle {
            id: root
            anchors.fill: parent
            color: review.palette.light ? "#eeeeef" : "#19191a"
            Widgets.CalendarWidget {
                x: 10; y: 10; width: 158; height: 158; look: review.palette
                widgetData: ({calendarFirstDay: 0})
            }
            Widgets.CalendarWidget {
                x: 180; y: 10; width: 338; height: 158; size: "m"; look: review.palette
                widgetData: ({calendarFirstDay: 1})
            }
            Widgets.CalendarWidget {
                x: 10; y: 180; width: 354; height: 354; size: "l"; look: review.palette
            }
            Widgets.ClockWidget { x: 530; y: 10; width: 195; height: 162; look: review.palette }
            Widgets.ClockWidget { x: 380; y: 180; width: 158; height: 158; look: review.palette }
            Widgets.ClockWidget { x: 380; y: 350; width: 338; height: 158; look: review.palette }
        }
    }
    function capture() {
        if (sample < 0) {
            CalendarState.queryStart = [new Date(2024, 1, 29, 23, 59, 59),
                new Date(2024, 2, 1), new Date(2024, 8, 30, 13, 5, 37)][phase]
            if (phase === 2)
                CalendarState.events = [1, 2, 3, 4].map(i => ({title: "Event " + i, time: "10:0" + i}))
            sample = 0
            driver.step(0)
            return
        }
        const file = theme + "-" + phases[phase] + "-" + sample * 25 + ".png"
        if (!root.grabToImage(frame => {
            if (!frame.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + file)) { Qt.exit(2); return }
            if (++sample < 5) { driver.step(55); return }
            if (++phase === phases.length) { Qt.quit(); return }
            sample = -1
            driver.step(500)
        })) Qt.exit(3)
    }
    ReviewTime { id: driver; onReady: review.capture() }
    Component.onCompleted: driver.step(1600)
}
