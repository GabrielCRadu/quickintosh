import QtQuick
import QtQuick.Controls.Basic
import qs.services

// A ruler with one line for each minute, which moves under a fixed mark.
Item {
    id: ruler
    property int minutes: 25
    property int minimum: 1
    property int maximum: 480
    property color accent: "white"
    property string label
    signal chosen(int minutes)

    readonly property real gap: 7
    property real shown: minutes
    readonly property int middle: Math.round(shown)
    readonly property int reach: Math.max(5, Math.floor(width / 2 / gap))
    Behavior on shown {
        enabled: !pointer.pressed
        NumberAnimation { duration: ShellMotion.duration(180); easing.type: Easing.OutCubic }
    }

    function choose(value) {
        const next = Math.max(minimum, Math.min(maximum, value))
        if (next !== minutes) chosen(next)
    }

    Repeater {
        model: 2 * ruler.reach + 1
        Item {
            id: mark
            required property int index
            readonly property int minute: ruler.middle + index - ruler.reach
            readonly property real distance: Math.abs(minute - ruler.shown) / ruler.reach
            visible: minute >= ruler.minimum && minute <= ruler.maximum && distance <= 1
            x: ruler.width / 2 + (minute - ruler.shown) * ruler.gap
            height: ruler.height
            Rectangle {
                width: 2
                x: -1
                height: mark.minute % 5 ? 17 : 28
                radius: 1
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: 7
                color: ruler.accent
                opacity: Math.max(.12, 1 - mark.distance)
            }
            Text {
                // The number of the chosen minute stands in the middle; no other may touch it.
                visible: mark.minute % 5 === 0 && Math.abs(mark.minute - ruler.shown) > 3.5
                x: -width / 2
                y: 3
                text: mark.minute
                color: ruler.accent
                opacity: .6 * (1 - mark.distance * .7)
                font.family: ShelfStyle.textFamily
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }
        }
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 3
        text: ruler.middle
        color: "#ffffff"
        font.family: ShelfStyle.textFamily
        font.pixelSize: 12
        font.weight: Font.DemiBold
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        text: "▴"
        color: ruler.accent
        font.pixelSize: 13
    }
    // For the keyboard and for screen readers.
    Slider {
        id: keys
        anchors.fill: parent
        from: ruler.minimum
        to: ruler.maximum
        stepSize: 1
        value: ruler.minutes
        Accessible.name: ruler.label
        onMoved: ruler.choose(value)
        handle: Item {}
        background: Rectangle {
            visible: keys.visualFocus
            color: "transparent"
            radius: 8
            border.width: 1
            border.color: "#8fffffff"
        }
    }
    MouseArea {
        id: pointer
        objectName: "shelf-ruler-pointer"
        property real pressedAt
        property int started
        property bool dragged
        property bool held: false
        anchors.fill: parent
        preventStealing: true
        cursorShape: dragged && pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onPressedChanged: if (held !== pressed) { held = pressed; ShelfState.interaction(held) }
        Component.onDestruction: if (held) ShelfState.interaction(false)
        onPressed: mouse => {
            pressedAt = mouse.x
            started = ruler.minutes
            dragged = false
            keys.forceActiveFocus(Qt.MouseFocusReason)
        }
        onPositionChanged: mouse => {
            if (!dragged && Math.abs(mouse.x - pressedAt) < 4) return
            dragged = true
            ruler.choose(started - Math.round((mouse.x - pressedAt) / ruler.gap))
        }
        onClicked: mouse => { if (!dragged) ruler.choose(started + Math.round((mouse.x - width / 2) / ruler.gap)) }
    }
}
