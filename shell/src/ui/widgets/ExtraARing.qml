import QtQuick
import qs.services

Item {
    id: dial
    property color tint: "#30d158"
    property color trackColor: Qt.rgba(1, 1, 1, .16)
    property real lineWidth: 5
    property real percent: 0

    property string fam: "SF Pro Text"
    property real valueSize: 14
    property string valueText: ""
    property color inkColor: "white"
    property bool showValue: true
    property bool charging: false
    property string glyph: ""
    property real glyphSize: 22
    readonly property bool symbolic: glyph.length > 0

    Canvas {
        id: plot
        anchors.fill: parent
        property real reading: dial.percent
        readonly property color stroke: dial.tint
        readonly property color base: dial.trackColor
        readonly property real thickness: dial.lineWidth
        Behavior on reading {
            NumberAnimation { easing.type: Easing.OutCubic; duration: ShellMotion.duration(500) }
        }
        onReadingChanged: requestPaint()
        onStrokeChanged: requestPaint()
        onBaseChanged: requestPaint()
        onThicknessChanged: requestPaint()
        onCanvasSizeChanged: requestPaint()

        function trace(context, radius, color, start, sweep) {
            context.beginPath()
            context.strokeStyle = color
            context.arc(width / 2, height / 2, radius, start, start + sweep)
            context.stroke()
        }
        onPaint: {
            const painter = getContext("2d")
            painter.reset()
            const radius = (Math.min(width, height) - thickness) / 2
            if (radius <= 0) return
            painter.lineCap = "round"
            painter.lineWidth = thickness
            const turn = 2 * Math.PI
            trace(painter, radius, base, 0, turn)
            if (reading > 0) trace(painter, radius, stroke, -turn / 4, turn * Math.min(1, reading / 100))
        }
    }

    ExtraAGlyph {
        kind: dial.glyph
        color: dial.inkColor
        visible: dial.symbolic
        width: dial.glyphSize
        height: width
        anchors { centerIn: parent; verticalCenterOffset: dial.charging ? -.18 * width : 0 }
    }
    Text {
        text: I18n.tr("⚡")
        visible: dial.symbolic && dial.charging
        anchors { centerIn: parent; verticalCenterOffset: .6 * dial.glyphSize }
        font { family: dial.fam; pixelSize: .46 * dial.glyphSize }
        color: dial.tint
        renderType: TextRendering.at(Window.window?.devicePixelRatio ?? Screen.devicePixelRatio)
    }
    Text {
        text: dial.valueText || Math.round(dial.percent) + "%"
        visible: dial.showValue && !dial.symbolic
        anchors.centerIn: parent
        color: dial.inkColor
        font { family: dial.fam; pixelSize: dial.valueSize; weight: Font.DemiBold }
        renderType: TextRendering.at(Window.window?.devicePixelRatio ?? Screen.devicePixelRatio)
    }
}
