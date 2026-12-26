pragma ComponentBehavior: Bound
import QtQuick
import qs.services

Rectangle {
    id: face
    required property url artwork
    required property bool dark
    required property bool playingSource
    property color sample: "transparent"
    readonly property bool tinted: playingSource && sample.a > 0
    radius: 22
    border.width: 1

    component Tone: GradientStop {
        required property color night
        required property color day
        required property real low
        required property real high
        color: {
            if (!face.tinted) return face.dark ? night : day
            const hue = Math.max(0, face.sample.hslHue)
            const saturation = face.sample.hslSaturation * (face.dark ? 0.75 : 0.85)
            return Qt.hsla(hue, Math.min(0.7, saturation), face.dark ? low : high, 1)
        }
        Behavior on color { ColorAnimation { duration: ShellMotion.duration(400) } }
    }
    gradient: Gradient {
        Tone { position: 0; night: "#38393D"; day: "#E9EAEB"; low: 0.29; high: 0.92 }
        Tone { position: 0.55; night: "#303135"; day: "#DFE0E2"; low: 0.23; high: 0.88 }
        Tone { position: 1; night: "#242529"; day: "#D6D7DA"; low: 0.15; high: 0.83 }
    }

    // Sample the photograph only while its tint can be seen. A new URL
    // invalidates the old result even if its decode finishes later.
    readonly property url requested: visible && playingSource ? artwork : ""
    onRequestedChanged: {
        sample = "transparent"
        probe.reload()
    }
    Canvas {
        id: probe
        width: 16
        height: 16
        visible: false
        property url pending: ""
        property int attempts: 0
        property bool ready: false
        Component.onCompleted: {
            ready = true
            reload()
        }
        function reload() {
            if (!ready) return
            retry.stop()
            if (pending.toString()) unloadImage(pending)
            pending = face.requested
            attempts = 0
            if (pending.toString()) load()
        }
        function load() {
            if (isImageLoaded(pending)) {
                requestPaint()
                return
            }
            ++attempts
            loadImage(pending)
            if (attempts < 9) retry.restart()
        }
        Timer {
            id: retry
            interval: 600
            onTriggered: {
                if (!probe.isImageLoaded(probe.pending)) probe.unloadImage(probe.pending)
                probe.load()
            }
        }
        onImageLoaded: {
            if (!pending.toString() || !isImageLoaded(pending)) return
            retry.stop()
            requestPaint()
        }
        onPaint: {
            if (!pending.toString() || !isImageLoaded(pending)) return
            const context = getContext("2d")
            context.clearRect(0, 0, width, height)
            context.drawImage(pending, 0, 0, width, height)
            const pixels = context.getImageData(0, 0, width, height).data
            const channels = [0, 0, 0]
            let total = 0
            for (let start = 0; start < pixels.length; start += 4) {
                const red = pixels[start] / 255
                const green = pixels[start + 1] / 255
                const blue = pixels[start + 2] / 255
                const chroma = Math.max(red, green, blue) - Math.min(red, green, blue)
                const weight = 0.05 + 4 * chroma * chroma
                total += weight
                channels[0] += weight * red
                channels[1] += weight * green
                channels[2] += weight * blue
            }
            if (total) face.sample = Qt.rgba(channels[0] / total, channels[1] / total, channels[2] / total, 1)
        }
    }
}
