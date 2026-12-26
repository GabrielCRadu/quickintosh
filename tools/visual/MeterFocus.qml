pragma Singleton
import QtQuick
import Quickshell

Singleton {
    property string phase: "work"
    property bool running: false
    property int remainingMs: 1350000
    property int cyclesCompleted: 0
    property int cyclesBeforeLongBreak: 4
    function _phaseDurationMs(name) { return name === "work" ? 1500000 : 300000 }
    function start() { running = true }
    function pause() { running = false }
    function skip() { phase = "break"; remainingMs = 90000; cyclesCompleted = 3 }
    function reset() { running = false; remainingMs = _phaseDurationMs(phase) }
}
