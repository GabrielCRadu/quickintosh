pragma ComponentBehavior: Bound
import QtQuick
import qs.services

Rectangle {
    id: face
    required property url artwork
    required property bool dark
    required property bool playingSource
    readonly property color sample: probe?.sample ?? "transparent"
    readonly property var probe: subscription.current
    readonly property real hue: Math.max(0, sample.hslHue)
    readonly property real saturation: Math.min(0.7, sample.hslSaturation * (dark ? 0.75 : 0.85))
    readonly property bool tinted: playingSource && sample.a > 0
    radius: 22
    border.width: 1

    component Tone: GradientStop {
        required property color night
        required property color day
        required property real low
        required property real high
        color: face.tinted ? Qt.hsla(face.hue, face.saturation, face.dark ? low : high, 1)
                           : (face.dark ? night : day)
        Behavior on color { ColorAnimation { duration: ShellMotion.duration(400) } }
    }
    gradient: Gradient {
        Tone { position: 0; night: "#38393D"; day: "#E9EAEB"; low: 0.29; high: 0.92 }
        Tone { position: 0.55; night: "#303135"; day: "#DFE0E2"; low: 0.23; high: 0.88 }
        Tone { position: 1; night: "#242529"; day: "#D6D7DA"; low: 0.15; high: 0.83 }
    }

    QtObject {
        id: subscription
        readonly property string key: face.visible && face.playingSource ? face.artwork.toString() : ""
        property var current: null
        property bool mounted: false

        function update() {
            if (!mounted) return
            if (current) AlbumSamples.release(current, face)
            current = key ? AlbumSamples.acquire(key, face) : null
        }

        onKeyChanged: update()
        Component.onCompleted: {
            mounted = true
            update()
        }
        Component.onDestruction: {
            mounted = false
            if (current) AlbumSamples.release(current, face)
        }
    }
}
