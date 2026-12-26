pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window

Item {
    id: lens
    property Item src: null
    property Item frame: null
    property url shaderUrl: Qt.resolvedUrl("liquidglass.frag.qsb")
    property real cornerR: 22
    property real thickness: 24
    property real strength: 1
    property real tint: 0.32
    property real rim: 0.5
    property real shadowAmt: 0.5
    property bool dark: true
    property bool protectTextContrast: false
    property bool inspectBackdrop: false
    readonly property bool failed: surface.status === ShaderEffect.Error
    readonly property bool ready: !!src && !!frame && frame.width > 0 && frame.height > 0
    readonly property real pad: 10
    property point fp: Qt.point(0, 0)

    // Ancestor transforms can change the sample origin without changing x or y.
    function locate() {
        const origin = mapToItem(frame, 0, 0)
        if (origin.x !== fp.x || origin.y !== fp.y) fp = origin
    }
    Component.onCompleted: locate()
    onFrameChanged: locate()
    onVisibleChanged: if (visible) locate()
    Connections {
        target: lens.visible ? lens.Window.window : null
        function onAfterAnimating() { lens.locate() }
    }

    Rectangle {
        anchors.fill: lens
        visible: !lens.ready || lens.failed
        color: Qt.rgba(0.12, 0.12, 0.14, 0.45)
        radius: lens.cornerR
        antialiasing: true
        border.color: Qt.rgba(1, 1, 1, 0.18)
        border.width: 1
    }
    ShaderEffect {
        id: surface
        anchors.fill: lens
        anchors.margins: -lens.pad
        visible: lens.ready && !lens.failed
        fragmentShader: lens.shaderUrl
        onStatusChanged: if (status === ShaderEffect.Error) console.warn("Lock glass:", log)

        property variant src: lens.src
        // Keep geometry and material parameters in separate uniform groups.
        property vector4d bounds: Qt.vector4d(width, height, lens.width, lens.height)
        property vector4d backdrop: Qt.vector4d(lens.fp.x - lens.pad, lens.fp.y - lens.pad,
                                               lens.frame?.width || 1, lens.frame?.height || 1)
        property vector4d profile: Qt.vector4d(lens.pad, lens.cornerR, Math.min(lens.height * 0.36, 26),
                                              lens.thickness * lens.strength * 1.6)
        property vector4d optics: Qt.vector4d(0.06 * lens.strength * 1.3, 0.05 * lens.strength * 1.6,
                                             lens.tint * 0.55, lens.rim)
        property real dark: Number(lens.dark)
        property real showSource: Number(lens.inspectBackdrop)
        property real textContrast: Number(lens.protectTextContrast)
        property real shadow: lens.shadowAmt
        property real vibrance: 1.25
        property real noiseLevel: 0.006
        property real softness: 1.5
    }
}
