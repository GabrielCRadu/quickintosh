import QtQuick
import qs.components
import qs.services

Item {
    id: meter
    required property string title
    required property real value
    required property string channel
    required property color tint
    required property string low
    required property string high
    property bool animate: false
    Timer { running: true; interval: 50; onTriggered: meter.animate = true }

    CFText {
        id: caption
        x: 14
        y: 9
        text: meter.title
        color: Theme.ink(parent, false)
        font { pixelSize: 13; weight: Font.Bold }
    }
    CFText {
        y: caption.y
        anchors { right: parent.right; rightMargin: 14 }
        visible: meter.channel !== "volume"
        color: Qt.rgba(1, 1, 1, 0.65)
        text: Math.round(Math.max(0, meter.value) * 100) + " %"
        font.pixelSize: 13
    }
    Item {
        id: line
        x: 14
        width: parent.width - x * 2
        y: caption.y + caption.height + 7
        height: 16
        CFVI {
            icon: meter.low
            color: "#bbffffff"
            size: 14
            anchors.verticalCenter: parent.verticalCenter
        }
        CFVI {
            icon: meter.high
            color: "white"
            size: 18
            anchors { right: parent.right; verticalCenter: parent.verticalCenter }
        }
        Rectangle {
            id: bar
            x: 22
            width: line.width - 48
            y: 5
            height: 6
            color: Qt.rgba(1, 1, 1, 0.20)
            radius: 3
            property real position: Math.min(1, Math.max(0, meter.value))
            Behavior on position {
                enabled: meter.animate
                SmoothedAnimation { velocity: 3 }
            }
            Rectangle {
                width: bar.position * bar.width
                height: bar.height
                radius: bar.radius
                color: meter.tint
            }
        }
        Row {
            x: bar.x
            y: line.height + 3
            visible: meter.channel !== "kbdbrt"
            Repeater {
                model: 10
                Item {
                    id: tick
                    required property int index
                    width: bar.width / 10
                    height: 5
                    Rectangle {
                        width: 3
                        height: 3
                        radius: 1.5
                        anchors.centerIn: parent
                        color: tick.index < Math.round(meter.value * 10) ? "white" : Qt.rgba(1, 1, 1, 0.28)
                        Behavior on color {
                            enabled: meter.animate
                            ColorAnimation { duration: ShellMotion.duration(80) }
                        }
                    }
                }
            }
        }
    }
}
