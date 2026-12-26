pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Singleton {
    id: root
    reloadableId: "nightShift"
    readonly property int minTemperature: 2500
    readonly property int maxTemperature: 6000
    // Only SettingsRuntime in the desktop shell owns the Wayland client.
    // Preferences windows publish intent through ShellConfig.
    property bool runtimeOwner: false
    property bool enabled: false
    property int temperature: 4000
    property bool available: false
    property bool probed: false
    property bool applied: false
    property bool stopping: false
    property bool external: false
    readonly property bool connected: external || (daemon.running && !stopping)
    property int retries: 0
    readonly property bool wanted: runtimeOwner && enabled && available && ShellConfig.ready

    function scheduledAt(now, start, end) {
        if (start === end) return false
        return start < end ? now >= start && now < end : now >= start || now < end
    }
    function toggle() { if (available) enabled = !enabled }
    function setTemperature(value) {
        if (Number.isFinite(value)) temperature = Math.max(minTemperature, Math.min(maxTemperature, Math.round(value)))
    }
    function restore() {
        if (!ShellConfig.ready) return
        setTemperature(ShellConfig.options.session.nightTemperature)
        enabled = ShellConfig.options.session.nightShift
    }
    function reconcile() {
        if (!wanted) {
            recover.stop()
            retries = 0
            adjust.stop()
            if (external) {
                external = false
                reset.running = true
            }
            verify.stop()
            applied = false
            if (daemon.running && !stopping) {
                stopping = true
                daemon.running = false
            }
        } else if (!stopping && !connected && !reset.running) {
            daemon.command = ["python3", "-I", Quickshell.shellPath("tools/night-shift.py"), String(temperature)]
            daemon.running = true
            verify.restart()
        }
    }
    function retry() {
        applied = false
        recover.interval = ++retries > 3 ? 30000 : 1200
        recover.restart()
    }
    onWantedChanged: reconcile()
    onEnabledChanged: if (ShellConfig.ready) ShellConfig.options.session.nightShift = enabled
    onTemperatureChanged: {
        applied = false
        if (ShellConfig.ready) ShellConfig.options.session.nightTemperature = temperature
        if (wanted) adjust.restart()
    }
    Component.onCompleted: restore()
    Connections {
        target: ShellConfig
        function onReadyChanged() { root.restore() }
    }
    Connections {
        target: ShellConfig.options.session
        function onNightShiftChanged() { root.restore() }
        function onNightTemperatureChanged() { root.restore() }
    }
    Process {
        command: ["sh", "-c", "command -v hyprsunset >/dev/null && command -v hyprctl >/dev/null"]
        running: true
        onExited: code => { root.probed = true; root.available = code === 0 }
    }
    Process {
        id: daemon
        onExited: code => {
            root.applied = false
            if (root.stopping) { root.stopping = false; root.reconcile() }
            else if (root.wanted && code === 10) {
                root.external = true
                adjust.restart()
            } else if (root.wanted) root.retry()
        }
    }
    Process {
        id: reset
        command: ["hyprctl", "hyprsunset", "identity", "true"]
        onExited: root.reconcile()
    }
    Timer { id: recover; interval: 1200; onTriggered: root.reconcile() }
    Timer {
        id: adjust
        interval: 140
        onTriggered: {
            if (!root.wanted || !root.connected) return
            if (apply.running) { restart(); return }
            apply.command = ["hyprctl", "hyprsunset", "temperature", String(root.temperature)]
            apply.running = true
        }
    }
    Process { id: apply; onExited: if (root.wanted) verify.restart() }
    Timer {
        id: verify
        interval: 300
        onTriggered: if (root.wanted && root.connected) readback.running = true
    }
    Process {
        id: readback
        command: ["hyprctl", "hyprsunset", "temperature"]
        stdout: StdioCollector {
            onStreamFinished: {
                if (!root.wanted || !root.connected) return
                root.applied = Number(text.trim()) === root.temperature
                if (root.applied) root.retries = 0
                else if (++root.retries < 4) adjust.restart()
                else {
                    root.external = false
                    if (daemon.running) daemon.running = false
                    else root.retry()
                }
            }
        }
    }
    // A late wake after suspend checks the live compositor, without polling at frame rate.
    Timer { interval: 30000; repeat: true; running: root.wanted; onTriggered: verify.restart() }
}
