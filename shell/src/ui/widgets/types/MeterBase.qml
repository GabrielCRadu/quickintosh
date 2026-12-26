import QtQuick

WidgetBase {
    id: card
    fullBleed: true

    readonly property bool compact: size === "s"
    readonly property bool wide: size === "m"
    readonly property bool tall: size === "l"
    readonly property bool night: !look?.light
    readonly property string typeface: widgetData?.widgetFont || "SF Pro Text"
    readonly property real unit: Math.max(0.01, Math.min(width / (compact ? 202 : 446),
                                                        height / (tall ? 446 : 202)))
    readonly property real span: width / unit
    readonly property real depth: height / unit
    readonly property real inset: 23
    readonly property real inner: span - 2 * inset

    function ink(darkAlpha, lightAlpha) {
        return night ? Qt.rgba(1, 1, 1, darkAlpha) : Qt.rgba(0, 0, 0, lightAlpha)
    }
    readonly property color textColor: ink(.90, .86)
    readonly property color secondary: ink(.52, .50)
    readonly property color actionColor: ink(.78, .72)
    readonly property color actionFill: ink(.12, .08)
    readonly property color track: ink(.16, .10)
}
