pragma Singleton
import Quickshell
import QtQuick
import qs.services

Singleton {
    id: timer
    reloadableId: "timerState"
    property double totalMs: 0
    property bool firing: false
    readonly property alias running: countdown.running
    readonly property alias endsAtMs: countdown.deadline
    property alias remainingAtPauseMs: countdown.held
    readonly property double remainingMs: firing ? 0 : countdown.left

    readonly property var recent: ShellConfig.options.session.recentTimers
    property bool restored: false
    function save() {
        ShellConfig.options.session.countdown = totalMs > 0
            ? { total: totalMs, end: running ? endsAtMs : 0, held: running ? 0 : remainingAtPauseMs, done: firing } : {}
    }
    function restore() {
        if (!ShellConfig.ready || restored) return
        restored = true
        const saved = ShellConfig.options.session.countdown
        if (!saved?.total || totalMs > 0) return
        totalMs = saved.total
        if (saved.end > Date.now()) countdown.begin(saved.end - Date.now())
        else if (saved.held > 0) countdown.hold(saved.held)
        else {
            firing = true
            if (!saved.done) bell.running = true
            save()
        }
    }
    Component.onCompleted: restore()
    Connections { target: ShellConfig; function onReadyChanged() { timer.restore() } }
    ClockChime { id: bell }
    ClockCountdown {
        id: countdown
        onExpired: {
            timer.firing = true
            timer.save()
            bell.running = true
        }
    }

    function start(ms) {
        if (!Number.isFinite(ms) || ms < 1) return
        bell.running = false
        firing = false
        totalMs = ms
        if (ms >= 1000 && ms < 360000000) {
            ShellConfig.options.session.recentTimers = [ms].concat(Array.from(recent).filter(v => v !== ms)).slice(0, 3)
        }
        countdown.begin(ms)
        save()
    }

    function pause() { countdown.freeze(); save() }
    function resume() {
        if (!running && !firing && countdown.held > 0)
            countdown.begin(countdown.held)
        save()
    }
    function cancel() {
        countdown.hold(0)
        countdown.deadline = 0
        totalMs = 0
        firing = false
        bell.running = false
        save()
    }
    function dismissFiring() { cancel() }

    function formatRemaining(ms) {
        const seconds = Math.ceil(ms / 1000)
        const minutes = Math.trunc(seconds / 60)
        const fields = minutes < 60 ? [minutes] : [Math.trunc(minutes / 60), String(minutes % 60).padStart(2, "0")]
        return fields.concat(String(seconds % 60).padStart(2, "0")).join(":")
    }
}
