import QtQuick
import QtQuick.Shapes

// The curves with which a notch comes out of the edge of the screen, on both sides of its surface.
Shape {
    id: wings
    property Item surface: parent
    property real reach: 28
    property alias color: shape.fillColor

    visible: reach > 0.5
    anchors.top: surface.top
    anchors.horizontalCenter: surface.horizontalCenter
    width: visible ? surface.width + 2 * reach : 0
    height: visible ? reach : 0
    preferredRendererType: Shape.CurveRenderer
    ShapePath {
        id: shape
        strokeWidth: -1
        fillColor: "black"
        startX: 0; startY: 0
        // One pixel under the surface, so that no line shows between them.
        PathQuad { x: wings.reach + 1; y: wings.reach; controlX: wings.reach; controlY: 0 }
        PathLine { x: wings.reach + 1; y: 0 }
        PathLine { x: 0; y: 0 }
        PathMove { x: wings.width - wings.reach - 1; y: 0 }
        PathLine { x: wings.width - wings.reach - 1; y: wings.reach }
        PathQuad { x: wings.width; y: 0; controlX: wings.width - wings.reach; controlY: 0 }
        PathLine { x: wings.width - wings.reach; y: 0 }
    }
}
