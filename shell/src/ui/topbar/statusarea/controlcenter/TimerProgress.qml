import QtQuick
import QtQuick.Shapes
import qs.services

// Data visualization only. The timer glyph is the catalog's timer.png.
Item {
    id: ring
    property real weight: 3
    readonly property real fraction: TimerState.totalMs > 0
        ? Math.max(0, Math.min(1, TimerState.remainingMs / TimerState.totalMs)) : 0
    Rectangle {
        anchors.fill: parent
        radius: width / 2
        color: "transparent"
        border.width: ring.weight
        border.color: Qt.alpha(Theme.ink(ring, false), 0.13)
    }
    Shape {
        anchors.fill: parent
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: Theme.accent
            strokeWidth: ring.weight
            capStyle: ShapePath.RoundCap
            PathAngleArc {
                centerX: ring.width / 2
                centerY: ring.height / 2
                radiusX: (ring.width - ring.weight) / 2
                radiusY: radiusX
                startAngle: -90
                sweepAngle: 360 * ring.fraction
            }
        }
    }
}
