import QtQuick
import Quickshell
import ReviewClock 1.0
import qs.services
import qs.ui.topbar.notch.dashboard
import qs.ui.installer.widgets

ShellRoot {
    id: review
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    readonly property var phases: ["intro", "busy", "error", "groups", "unsupported", "ready", "current",
                                   "cancelled", "failed", "remaining", "done", "run-0", "run-25", "run-50", "run-75", "run-100"]
    property int index: -1
    property bool closed: false
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }
    PanelWindow {
        anchors { top: true; left: true }
        implicitWidth: 800
        implicitHeight: 680
        Rectangle {
            id: scene
            anchors.fill: parent
            color: Theme.isLight ? "#e6e6ea" : "#212127"
            Rectangle {
                width: 800; height: 220
                color: "black"
                CalendarExpanded {
                    id: calendar
                    anchors.fill: parent
                    onCloseRequested: review.closed = true
                }
            }
            DepsStepper { id: wizard; x: 20; y: 240; width: 760 }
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
        const buttons = controls(wizard, item => item instanceof IButton)
        const back = buttons.find(b => !b.main)
        const next = buttons.find(b => b.main)
        if (index === 0) ShellConfig.options.appearance.mode = theme
        if (index === 1) {
            next.clicked()
            InstallerState.planBusy = true
            calendar.monthOffset = -36
            CalendarState.events = Array.from({length: 5}, (_, i) => ({time: "10:00", title: "Meeting ".repeat(i + 1)}))
        }
        if (index === 2) {
            InstallerState.planBusy = false
            calendar.monthOffset = 7
        }
        if (index === 3) {
            calendar.monthOffset = 0
            InstallerState.plan = {supported: false, repo: ["alpha", "beta"]}
        }
        if (index === 4) {
            back.clicked()
            if (wizard.step !== 0) return Qt.exit(4)
            next.clicked()
            next.clicked()
        }
        if (index === 5) InstallerState.plan = {supported: true, repo: ["alpha", "beta"]}
        if (index === 6) InstallerState.missing = 0
        if (index === 7) {
            InstallerState.missing = 2
            InstallerState.depsResult = "cancelled"
        }
        if (index === 8) {
            InstallerState.depsLog = "Failure\n".repeat(25) + "Last line"
            InstallerState.depsResult = "failed"
        }
        if (index === 9) {
            next.clicked()
            if (InstallerState.action !== "install") return Qt.exit(5)
            InstallerState.depsResult = "ok"
            InstallerState.depsRunning = false
        }
        if (index === 10) InstallerState.missing = 0
        if (index === 11) {
            next.clicked()
            if (wizard.step !== 0) return Qt.exit(6)
            InstallerState.missing = 2
            InstallerState.depsLog = "Installing packages"
            next.clicked()
            next.clicked()
            next.clicked()
        }
        if (index === phases.length) {
            controls(calendar, item => item instanceof CtrlButton)[0].clicked()
            return Qt.exit(closed ? 0 : 7)
        }
        driver.step(index > 11 ? 275 : index === 11 ? 0 : 500)
    }
    ReviewTime {
        id: driver
        onReady: {
            if (review.index < 0) { review.advance(); return }
            const i = review.index
            const expected = i < 1 ? 0 : i < 4 ? 1 : i === 9 || i === 10 ? 3 : 2
            const next = review.controls(wizard, item => item instanceof IButton && item.main)[0]
            if (wizard.step !== expected || next.enabled !== (i !== 1 && i !== 2 && i < 11)
                || calendar.rows !== (i === 1 ? 4 : i === 2 ? 6 : 5)
                || calendar.events.length !== (i ? 4 : 0) || Theme.mode !== review.theme) {
                console.error("Unexpected phase", i, wizard.step, next.enabled, calendar.rows, calendar.events.length)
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
