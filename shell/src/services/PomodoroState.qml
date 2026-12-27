pragma Singleton
import QtQuick
import Quickshell

Singleton {
    id: focus
    reloadableId: "pomodoroState"

    property int cyclesCompleted: 0
    property int cyclesBeforeLongBreak: 4
    property string phase: "work"
    property int breakMinutes: 5
    property int longBreakMinutes: 15
    property int workMinutes: 25

    readonly property alias running: session.running
    readonly property alias endsAtMs: session.deadline
    readonly property alias remainingMs: session.left
    property alias remainingAtPauseMs: session.held
    // What was left of the phases that wait while another one is current.
    property var waiting: ({})
    readonly property string restPhase: phase === "longBreak" || waiting.longBreak !== undefined ? "longBreak" : "break"

    ClockCountdown {
        id: session
        onExpired: focus.skip()
    }
    ClockChime { id: bell }
    Component.onCompleted: reset()

    function _phaseDurationMs(name) {
        const minutes = {work: workMinutes, longBreak: longBreakMinutes, "break": breakMinutes}
        return (minutes[name] ?? breakMinutes) * 60000
    }

    function leftFor(name) {
        return name === phase ? session.left : waiting[name] ?? _phaseDurationMs(name)
    }
    function _wait(name, ms) {
        const next = Object.assign({}, waiting)
        if (ms === undefined) delete next[name]
        else next[name] = ms
        waiting = next
    }
    function minutesFor(name) { return _phaseDurationMs(name) / 60000 }
    function setMinutes(name, minutes) {
        if (name === "work") workMinutes = minutes
        else if (name === "longBreak") longBreakMinutes = minutes
        else breakMinutes = minutes
        restart(name)
    }
    // From its full length again, without a word about the other phases.
    function restart(name) {
        if (name === phase) session.hold(_phaseDurationMs(name))
        else _wait(name)
    }
    // Goes on with this phase; the one that ran keeps the time it had left.
    function resume(name) {
        if (name !== phase) {
            const ms = leftFor(name)
            session.freeze()
            // Its last moment may have passed just now, which already chose the next phase.
            if (name !== phase) {
                _wait(phase, session.held)
                _wait(name)
                phase = name
                session.hold(ms)
            }
        }
        start()
    }

    function select(name) {
        _wait(name)
        phase = name
        session.hold(_phaseDurationMs(name))
    }
    function start() {
        if (!running)
            session.begin(session.held > 0 ? session.held : _phaseDurationMs(phase))
    }
    function pause() { session.freeze() }
    function reset() {
        cyclesCompleted = 0
        waiting = {}
        select("work")
    }
    function skip() {
        let next = "work"
        if (phase === "work") {
            const completed = cyclesCompleted + 1
            cyclesCompleted = completed
            next = completed % cyclesBeforeLongBreak ? "break" : "longBreak"
        }
        select(next)
        bell.running = true
    }
}
