import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Io
import Quickshell.Services.Pipewire
import qs.components
import qs.services

Scope {
    id: root
    property bool blocked: false
    property bool batteryShowing: false
    property bool _visible: false
    property real brtValue: BrightnessController.value
    property real kbdBrtValue
    property bool _kbdReady: false
    property real _lastKbdValue: -1
    property string _kbdPath
    property string _kbdMaxPath
    property bool _kbdFound: false

    readonly property var output: Pipewire.defaultAudioSink
    readonly property var audio: output?.audio || null
    readonly property bool available: !blocked && !batteryShowing
    property string channel: ""
    property string title
    property color tint
    property string low
    property string high
    readonly property real liveValue: {
        switch (channel) {
        case "volume": return audio && !audio.muted ? audio.volume : 0
        case "brightness": return brtValue
        case "kbdbrt": return kbdBrtValue
        default: return 0
        }
    }

    property bool initialized: false
    Timer { interval: 1200; running: true; onTriggered: root.initialized = true }
    Timer { interval: 1000; running: true; onTriggered: _panelLoader.active = true }
    Timer { id: expiry; interval: 2400; onTriggered: root.dismiss() }
    Presence {
        id: lifetime
        exitDuration: Math.min(ShellMotion.fade(), 140)
        wanted: root._visible
    }

    function dismiss() {
        expiry.stop()
        _visible = false
    }
    function present(kind, label, ink, minimum, maximum) {
        if (!available) return
        channel = kind
        title = label
        tint = ink
        low = minimum
        high = maximum
        expiry.restart()
        _panelLoader.active = true
        _visible = true
    }

    function volume(adjusted) {
        if (!initialized || !available || AudioFeedback.suppressed) return
        if (adjusted && audio?.muted && audio.volume > 0) {
            audio.muted = false
            return
        }
        const label = output?.properties?.["node.description"] || output?.name || "Volume"
        present("volume", label, "white", "volume/audio-volume-1.svg", "volume/audio-volume-3.svg")
    }

    PwObjectTracker { objects: root.output ? [root.output] : [] }
    Connections {
        target: root.audio
        function onVolumeChanged() { root.volume(true) }
        function onMutedChanged() { root.volume(false) }
    }
    Connections {
        target: AudioFeedback
        function onSuppressedChanged() {
            if (root.channel === "volume" && AudioFeedback.suppressed) root.dismiss()
        }
    }
    onBlockedChanged: if (blocked) dismiss()
    onBrtValueChanged: if (initialized)
        present("brightness", I18n.tr("Luminosité"), Theme.accent, "sun-small.svg", "sun-huge.svg")
    onKbdBrtValueChanged: if (_kbdReady)
        present("kbdbrt", I18n.tr("Luminosité clavier"), "#FFD60A",
                "brightness/display-brightness-off-symbolic.svg", "brightness/display-brightness-symbolic.svg")

    Process {
        id: _kbdInitProc
        command: ["sh", "-c", "name=$(ls /sys/class/leds/ | grep -i kbd | head -1); [ -n \"$name\" ] && echo \"$name\" && [ -e \"/sys/class/leds/$name/brightness_hw_changed\" ] && echo key"]
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.trim().split("\n")
                if (lines[0] === "") return
                const folder = "/sys/class/leds/" + lines[0]
                root._kbdNotifies = lines[1] === "key"
                root._kbdMaxPath  = folder + "/max_brightness"
                root._kbdPath     = folder + "/brightness"
                root._kbdFound    = true
            }
        }
    }

    property bool _kbdNotifies: false
    property real _kbdMax: 0
    function _readKbd() {
        const v = parseFloat(_kbdValue.text()) / root._kbdMax
        if (!(root._kbdMax > 0) || isNaN(v)) return
        if (root._lastKbdValue < 0) {
            root._lastKbdValue = v
            root.kbdBrtValue = v
        } else if (Math.abs(v - root._lastKbdValue) > 0.01) {
            root._kbdReady = true
            root._lastKbdValue = v
            root.kbdBrtValue = v
        }
    }

    FileView {
        path: root._kbdMaxPath
        printErrors: false
        onLoaded: { root._kbdMax = parseFloat(text()) || 0; root._readKbd() }
    }

    FileView {
        id: _kbdValue
        path: root._kbdPath
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root._readKbd()
    }

    // Reading this file fails until the key is first used; only its changes matter.
    FileView {
        path: root._kbdNotifies ? root._kbdPath.replace(/brightness$/, "brightness_hw_changed") : ""
        preload: false
        printErrors: false
        watchChanges: true
        onFileChanged: _kbdValue.reload()
    }

    Timer {
        id: _kbdPoll
        interval: 300
        repeat:   true
        running:  root._kbdFound && !root._kbdNotifies
        onTriggered: _kbdValue.reload()
    }

    Component.onCompleted: {
        BrightnessController.refresh()
        _kbdInitProc.running = true
    }

    Loader {
        id: _panelLoader
        active: false
        asynchronous: !root._visible
        sourceComponent: IndicatorPanel {
            WlrLayershell.namespace: "quickshell:osd"
            visible: lifetime.present
            shown: root._visible
            level: true
            content: LevelReadout {
                title: root.title
                channel: root.channel
                value: root.liveValue
                low: root.low
                high: root.high
                tint: root.tint
            }
        }
    }
}
