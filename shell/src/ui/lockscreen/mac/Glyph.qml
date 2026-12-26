import QtQuick
import QtQuick.Effects
import Quickshell

Item {
    id: symbol
    property string kind: ""
    property color color: "white"
    implicitWidth: 18
    implicitHeight: 18

    // Optical sizes include the transparent margin of the shelf PNGs.
    readonly property real side: Math.min(width, height)
    readonly property string asset: {
        switch (kind) {
        case "prev": return "backward"
        case "next": return "forward"
        case "note": return "music"
        case "play": case "pause": return kind
        default: return ""
        }
    }

    Image {
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        anchors.horizontalCenterOffset: symbol.kind === "play" ? .03 * symbol.side : 0
        anchors.verticalCenterOffset: symbol.kind === "note" ? -.05 * symbol.side : 0
        width: symbol.side * (symbol.kind === "play" ? .77 : symbol.kind === "pause" ? .96
                              : symbol.kind === "note" ? .875 : 1.05)
        height: symbol.side * (symbol.kind === "play" ? .82 : symbol.kind === "pause" ? .93
                               : symbol.kind === "note" ? 1.04 : 1.21)
        source: symbol.asset ? Qt.resolvedUrl(Quickshell.shellDir + "/island-shelf/icons/review/" + symbol.asset + ".png") : ""
        mipmap: true
        opacity: symbol.color.a
        layer.enabled: symbol.color.r !== 1 || symbol.color.g !== 1 || symbol.color.b !== 1
        layer.effect: MultiEffect {
            colorization: 1
            colorizationColor: Qt.rgba(symbol.color.r, symbol.color.g, symbol.color.b, 1)
        }
    }
}
