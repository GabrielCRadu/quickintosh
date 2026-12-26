import QtQuick
import qs.services

Item {
    id: slider
    property real u: 1
    property real value: 0
    property color trackColor: Qt.rgba(1, 1, 1, .2)
    property color knobColor: "white"
    property color fillColor: "white"
    signal moved(real v)

    height: u * 22
    opacity: enabled ? 1 : .4
    function limit(fraction) { return Math.min(1, Math.max(0, fraction)) }
    function seek(position) { moved(limit((position - rail.x) / rail.width)) }

    Rectangle {
        id: rail
        x: 14 * slider.u
        width: Math.max(1, slider.width - 2 * x)
        height: 5 * slider.u
        y: (slider.height - height) / 2
        radius: height / 2
        color: slider.trackColor
        property real fraction: slider.limit(slider.value)
        Behavior on fraction {
            enabled: !pointer.pressed
            NumberAnimation { easing.type: Easing.OutCubic; duration: ShellMotion.duration(160) }
        }
        Rectangle {
            width: rail.width * rail.fraction
            height: rail.height
            color: slider.fillColor
            radius: rail.radius
        }
    }
    Rectangle {
        property real pressure: pointer.pressed ? 1 : 0
        property real proximity: pointer.pressed || pointer.containsMouse ? 1 : 0
        Behavior on pressure {
            NumberAnimation {
                duration: pointer.pressed ? 420 : 300
                easing { type: Easing.OutBack; overshoot: 3 }
            }
        }
        Behavior on proximity {
            NumberAnimation {
                duration: ShellMotion.duration(220)
                easing { type: Easing.OutBack; overshoot: 2.2 }
            }
        }
        x: rail.x + rail.width * rail.fraction - width / 2
        y: (slider.height - height) / 2
        width: slider.u * (25 + 7 * pressure)
        height: slider.u * (17 + 3 * pressure)
        scale: 1 + Math.min(1.3, proximity) * .08
        radius: Math.min(height / 2, slider.u * (9 + 3 * pressure))
        color: slider.knobColor
        border { width: 1; color: Qt.rgba(0, 0, 0, .08) }
    }
    MouseArea {
        id: pointer
        anchors.fill: parent
        preventStealing: true
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onPressed: event => slider.seek(event.x)
        onPositionChanged: event => { if (pressed) slider.seek(event.x) }
    }
}
