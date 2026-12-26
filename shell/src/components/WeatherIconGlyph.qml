import QtQuick
import Quickshell

Item {
    id: icon
    property string kind: "sun"
    property real size: 18
    implicitWidth: size
    implicitHeight: size
    Accessible.ignored: true

    // The island artwork occupies a 368 px optical box on a 512 px canvas.
    // Fit that box inside the forecast slot, leaving labels and rows unchanged.
    readonly property string asset: {
        switch (kind) {
        case "sun": return "clear-day"
        case "moon": return "clear-night"
        case "partly": return "partly-day"
        case "partlyNight": return "partly-night"
        case "cloud": return "overcast"
        case "storm": return "thunder"
        case "rain": case "snow": case "fog": return kind
        default: return ""
        }
    }
    readonly property real fraction: {
        switch (kind) {
        case "sun": return .99
        case "moon": return .69
        case "partly": return .95
        case "partlyNight": return .88
        case "cloud": return .83
        case "fog": return .79
        case "storm": return .74
        case "snow": return .81
        case "rain": return size < 17 ? .81 : .87
        default: return 1
        }
    }

    Image {
        readonly property real slot: Math.min(icon.width, icon.height)
        anchors.centerIn: parent
        anchors.alignWhenCentered: false
        anchors.verticalCenterOffset: icon.kind === "partly" || icon.kind === "partlyNight"
            ? -.06 * slot : icon.kind === "cloud" ? -.025 * slot : 0
        width: slot * icon.fraction * 512 / 368
        height: width
        source: icon.asset ? Qt.resolvedUrl(Quickshell.shellDir + "/island-shelf/icons/weather/" + icon.asset + ".png") : ""
        sourceSize: Qt.size(Math.ceil(width * Screen.devicePixelRatio), Math.ceil(height * Screen.devicePixelRatio))
        mipmap: true
        fillMode: Image.PreserveAspectFit
    }
}
