import QtQuick
import Quickshell

Item {
    id: rim
    property real radius: 20
    property real rasterScale: 1
    property color baseColor: "#10000000"
    property color glowColor: Qt.rgba(1, 1, 1, .15)
    property real glowEdgeBand: .04
    property vector2d lightDir: Qt.vector2d(1, 1)

    readonly property real density: Screen.devicePixelRatio * rasterScale
    layer.enabled: true
    layer.smooth: true
    layer.textureSize: Qt.size(Math.max(1, Math.ceil(width * density)),
                               Math.max(1, Math.ceil(height * density)))

    function channels(tint: color): vector4d {
        return Qt.vector4d(tint.r, tint.g, tint.b, tint.a)
    }

    ShaderEffect {
        anchors.fill: rim
        readonly property vector2d extent: Qt.vector2d(rim.width / 2, rim.height / 2)
        readonly property vector2d illumination: rim.lightDir
        readonly property real rounding: Math.max(0, Math.min(rim.radius, extent.x, extent.y))
        readonly property real band: rim.glowEdgeBand
        readonly property vector4d fillTint: rim.channels(rim.baseColor)
        readonly property vector4d reflection: rim.channels(rim.glowColor)
        vertexShader: Qt.resolvedUrl(Quickshell.shellDir + "/assets/shaders/grxframe.vert.qsb")
        fragmentShader: Qt.resolvedUrl(Quickshell.shellDir + "/assets/shaders/grxframe.frag.qsb")
    }
}
