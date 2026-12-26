pragma ComponentBehavior: Bound
import QtQuick
import qs.services

Item {
    id: progress
    required property real unit
    required property real inset
    required property string family
    required property color foreground
    required property color rail
    required property color fill
    required property color highlight
    readonly property real duration: MprisState.length
    readonly property bool preview: pointer.pressed || hold.running
    readonly property real seconds: preview ? fraction * duration : MprisState.position
    readonly property real ratio: duration > 0 ? bounded(seconds / duration) : 0
    property real fraction: 0

    function bounded(n) { return Math.min(1, Math.max(0, n)) }
    function stamp(value) {
        const whole = Math.floor(Math.max(0, value))
        return Math.floor(whole / 60) + ":" + String(whole % 60).padStart(2, "0")
    }

    // Hold the preview while the player acknowledges the seek.
    Timer { id: hold; interval: 900 }
    onDurationChanged: hold.stop()
    Rectangle {
        id: track
        readonly property bool active: pointer.containsMouse || pointer.pressed
        x: progress.inset * progress.unit
        width: (progress.width / progress.unit - 2 * progress.inset) * progress.unit
        y: (progress.height / progress.unit - 95.5) * progress.unit - height / 2
        height: progress.unit * (active ? 11 : 7)
        radius: height / 2
        color: progress.rail
        Behavior on height {
            NumberAnimation { easing.type: Easing.OutCubic; duration: ShellMotion.duration(140) }
        }
        Rectangle {
            height: track.height
            radius: track.radius
            width: progress.duration > 0 && MprisState.hasPlayer ? Math.max(height, track.width * progress.ratio) : 0
            color: track.active ? progress.highlight : progress.fill
            Behavior on color { ColorAnimation { duration: ShellMotion.duration(140) } }
        }
        MouseArea {
            id: pointer
            width: track.width
            y: -14 * progress.unit
            height: track.height - 2 * y
            hoverEnabled: true
            preventStealing: true
            enabled: MprisState.canSeek && progress.duration > 0 && MprisState.hasPlayer
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onPressed: event => {
                hold.stop()
                progress.fraction = progress.bounded(event.x / width)
            }
            onPositionChanged: event => {
                if (pressed) progress.fraction = progress.bounded(event.x / width)
            }
            onReleased: {
                hold.restart()
                MprisState.seek(progress.fraction * progress.duration)
            }
        }
    }
    component Counter: Text {
        y: (progress.height / progress.unit - 75.2) * progress.unit - height / 2
        height: progress.unit * 18
        verticalAlignment: Text.AlignVCenter
        color: progress.foreground
        renderType: Text.CurveRendering
        font {
            family: progress.family
            pixelSize: progress.unit * 13
            weight: Font.Medium
        }
    }
    Counter {
        x: track.x
        text: MprisState.hasPlayer ? progress.stamp(progress.seconds) : ""
    }
    Counter {
        x: (progress.width / progress.unit - progress.inset) * progress.unit - width
        visible: progress.duration > 0
        text: I18n.tr("−") + progress.stamp(progress.duration - progress.seconds)
    }
}
