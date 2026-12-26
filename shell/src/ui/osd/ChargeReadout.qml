import QtQuick
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.components

Item {
    id: gauge
    required property string title
    required property real value
    property bool accessory: false
    property bool earbuds: false
    property bool plugged: false
    readonly property color accent: {
        if (plugged && !accessory) return "#30D158"
        if (value <= 10) return "#FF453A"
        if (value <= 20) return "#FF9F0A"
        return accessory ? "#30D158" : "white"
    }
    readonly property string symbol: {
        if (accessory) return "bluetooth/bluetooth.svg"
        const level = 10 * Math.min(10, Math.max(0, Math.round(value / 10)))
        return "battery/battery-" + String(level).padStart(3, "0") + (plugged ? "-charging.svg" : ".svg")
    }
    RowLayout {
        anchors { fill: parent; leftMargin: 14; rightMargin: 14 }
        spacing: 10
        CFVI {
            Layout.alignment: Qt.AlignVCenter
            size: gauge.accessory ? 18 : 20
            visible: !gauge.earbuds
            color: gauge.accessory ? Theme.textPrimary : "#ccffffff"
            icon: gauge.symbol
        }
        Image {
            visible: gauge.earbuds
            source: visible ? Qt.resolvedUrl(Quickshell.shellDir + "/assets/icons/devices/airpods.png") : ""
            sourceSize: Qt.size(44, 44)
            fillMode: Image.PreserveAspectFit
            Layout.alignment: Qt.AlignVCenter
            width: 22
            height: 18
        }
        ColumnLayout {
            spacing: 2
            Layout.alignment: Qt.AlignVCenter
            Layout.fillWidth: true
            CFText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: gauge.title
                elide: Text.ElideRight
                color: gauge.accessory ? Theme.textPrimary : Theme.ink(parent, false)
                font { weight: Font.Bold; pixelSize: 13 }
            }
            CFText {
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                color: gauge.accessory ? Theme.textSecondary : Qt.rgba(1, 1, 1, 0.55)
                text: gauge.accessory ? I18n.tr("Connecté") : I18n.tr("Batterie système")
                font.pixelSize: 11
            }
        }
        Item {
            width: 42
            height: 42
            visible: !gauge.accessory || gauge.value >= 0
            Layout.alignment: Qt.AlignVCenter
            Canvas {
                anchors.fill: parent
                readonly property real fraction: Math.min(1, Math.max(0, gauge.value / 100))
                readonly property color tone: gauge.accent
                onFractionChanged: requestPaint()
                onToneChanged: requestPaint()
                onVisibleChanged: if (visible) requestPaint()
                function strokeArc(painter, start, length, ink) {
                    painter.strokeStyle = ink
                    painter.beginPath()
                    painter.arc(width / 2, height / 2, width / 2 - 3.5, start, start + length)
                    painter.stroke()
                }
                onPaint: {
                    const painter = getContext("2d")
                    const turn = Math.PI * 2
                    painter.clearRect(0, 0, width, height)
                    painter.lineWidth = 4
                    strokeArc(painter, 0, turn, Qt.rgba(1, 1, 1, 0.18))
                    if (fraction > 0) {
                        painter.lineCap = "round"
                        strokeArc(painter, -turn / 4, turn * fraction, tone)
                    }
                }
            }
            CFText {
                color: gauge.accessory ? Theme.textPrimary : Theme.ink(parent, false)
                text: gauge.value >= 0 ? String(Math.round(gauge.value)) : ""
                font { weight: Font.Bold; pixelSize: 12 }
                anchors.centerIn: parent
            }
        }
        CFText {
            Layout.alignment: Qt.AlignVCenter
            visible: gauge.accessory && gauge.value < 0
            color: Theme.textSecondary
            font.pixelSize: 12
            text: gauge.accessory ? I18n.tr("N/A") : ""
        }
    }
}
