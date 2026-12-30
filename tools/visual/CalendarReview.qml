import QtQuick
import Quickshell
import ReviewClock 1.0
import qs.services
import qs.ui.topbar.notch.dashboard

ShellRoot {
    id: review
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    readonly property var phases: ["empty", "short", "long", "events"]
    property int index: -1
    property bool closed: false
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }
    PanelWindow {
        anchors { top: true; left: true }
        implicitWidth: 800
        implicitHeight: 220
        Rectangle {
            id: scene
            anchors.fill: parent
            color: "black"
            CalendarExpanded {
                id: calendar
                anchors.fill: parent
                onCloseRequested: review.closed = true
            }
        }
    }
    function controls(item, type) {
        if (type(item)) return [item]
        let result = []
        for (const child of item.children) result = result.concat(controls(child, type))
        return result
    }
    function advance() {
        ++index
        if (index === 0) ShellConfig.options.appearance.mode = theme
        if (index === 1) {
            // February 2021 has four rows and September 2024 six.
            calendar.monthOffset = -36
            CalendarState.events = Array.from({length: 5}, (_, i) => ({time: "10:00", title: "Meeting ".repeat(i + 1)}))
        }
        if (index === 2) calendar.monthOffset = 7
        if (index === 3) calendar.monthOffset = 0
        if (index === phases.length) {
            controls(calendar, item => item instanceof CtrlButton)[0].clicked()
            return Qt.exit(closed ? 0 : 7)
        }
        driver.step(500)
    }
    ReviewTime {
        id: driver
        onReady: {
            if (review.index < 0) { review.advance(); return }
            const i = review.index
            if (calendar.rows !== (i === 1 ? 4 : i === 2 ? 6 : 5)
                || calendar.events.length !== (i ? 4 : 0) || Theme.mode !== review.theme) {
                console.error("Unexpected phase", i, calendar.rows, calendar.events.length)
                Qt.exit(8)
                return
            }
            const path = Quickshell.env("REVIEW_PATH") + "/" + review.theme + "-" + review.phases[i] + ".png"
            if (!scene.grabToImage(result => {
                if (!result.saveToFile(path)) { Qt.exit(2); return }
                review.advance()
            })) Qt.exit(3)
        }
    }
    Component.onCompleted: driver.step(500)
}
