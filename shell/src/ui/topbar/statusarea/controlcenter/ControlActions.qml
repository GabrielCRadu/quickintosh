import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

Scope {
    id: root
    // The owner keeps this true throughout its exit animation and loader teardown.
    property bool overlayActive: false
    property string pendingCapture: ""
    readonly property bool capturePending: pendingCapture !== ""
    property string phoneError: ""
    onPhoneErrorChanged: {
        if (phoneError) phoneErrorExpiry.restart()
        else phoneErrorExpiry.stop()
    }
    Timer { id: phoneErrorExpiry; interval: 6000; onTriggered: root.dismissPhoneError() }
    function dismissPhoneError() { phoneError = '' }
    signal closeRequested()

    function requestCapture(kind) {
        if (capturePending || (!['region', 'fullscreen', 'color', 'ocr'].includes(kind))) return
        pendingCapture = kind
        closeRequested()
        dispatchCapture()
    }
    function dispatchCapture() {
        if (overlayActive || !capturePending) return
        // Let Loader finish deleting the layer surface before starting the worker.
        Qt.callLater(function() {
            if (root.overlayActive || !root.capturePending) return
            const kind = root.pendingCapture
            root.pendingCapture = ''
            if (kind === 'color') picker.running = true
            else if (kind === 'ocr') CaptureState.launch(kind)
            else CaptureState.open(kind)
        })
    }
    onOverlayActiveChanged: {
        dispatchCapture()
        if (!overlayActive) dismissPhoneError()
    }

    // The bundled picker owns a surface on every output, so the pointer
    // can cross outputs after the Control Center has disappeared.
    Process {
        id: picker
        command: ["hyprpicker", "--format=hex", "--no-fancy", "--autocopy", "--notify"]
        onExited: code => {
            if (code !== 0 && code !== 1) console.warn("Color picker exited", code)
        }
    }

    function openPhone() {
        if (phone.running) return
        phoneError = ''
        phone.running = true
    }
    Process {
        id: phone
        // The shell always starts, so a missing optional executable has an exit
        // status too. No backgrounding: launch failures remain observable.
        command: ['sh', '-c', 'for app in localsend_app localsend kdeconnect-app; do if command -v "$app" >/dev/null 2>&1; then exec "$app"; fi; done; exit 127']
        stderr: StdioCollector {
            onStreamFinished: if (text.trim()) console.warn('Nearby sharing:', text.trim())
        }
        onExited: (code, status) => {
            if (code === 127) root.phoneError = 'No nearby sharing service available'
            else if (code !== 0 || status !== 0) root.phoneError = 'Could not open nearby sharing.'
        }
    }
}
