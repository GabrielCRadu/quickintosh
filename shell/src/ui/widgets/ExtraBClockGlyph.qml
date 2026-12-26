pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.impl as Controls

Item {
    id: mark
    required property string kind
    property color color: "#ff9f0a"
    implicitWidth: 16
    implicitHeight: 16
    readonly property real side: Math.min(width, height)
    readonly property bool quotation: kind === "quote"
    readonly property string file: {
        switch (kind) {
        case "timer": return "av_timer"
        case "stopwatch": return "timer"
        case "quote": return "format_quote"
        default: return ""
        }
    }

    Controls.IconImage {
        visible: mark.file.length > 0
        anchors.centerIn: parent
        width: mark.side * (mark.quotation ? 1.29 : mark.kind === "timer" ? 1.14 : 1.04)
        height: width
        sourceSize: Qt.size(96, 96)
        source: mark.file ? Qt.resolvedUrl("../../assets/icons/widgets/" + mark.file + ".png") : ""
        color: mark.color
        mipmap: true
        mirrorVertically: mark.quotation
    }
}
