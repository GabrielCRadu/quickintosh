import QtQuick
import Quickshell
import qs.services

WidgetBase {
    id: host
    fullBleed: true
    variant: "analog"

    Loader {
        anchors.fill: parent
        sourceComponent: {
            switch (host.variant) {
            case "digital": return digital
            case "numbered":
            case "indices":
            case "quarter": return localZone
            case "":
            case "analog": return secondsDisplay
            default: return null
            }
        }
    }

    Component {
        id: digital
        DigitalClockWidget { look: host.look; size: host.size }
    }
    Component {
        id: localZone
        ZoneDial {
            localClock: true
            ink: host.look?.primary || Theme.textPrimary
            face: host.variant
        }
    }
    Component {
        id: secondsDisplay
        Item {
            id: dial
            readonly property real unit: Math.min(width, height) / 158
            readonly property color ink: host.look?.light ? "#0C0D0F" : "white"
            readonly property real horizontal: width / 2 - 9 * unit
            readonly property real vertical: height / 2 - 9 * unit
            readonly property real corner: Math.max(22 - 9 * unit, 4 * unit)

            readonly property int secs: clock.seconds

            SystemClock { id: clock; precision: SystemClock.Seconds }

            // Measure along the ray to a straight edge or the arc at the corner.
            function distance(x, y) {
                const edge = Math.min(horizontal / x, vertical / y)
                const right = horizontal - corner
                const bottom = vertical - corner
                if (edge * x <= right || edge * y <= bottom)
                    return edge
                const perpendicular = x * bottom - y * right
                return x * right + y * bottom
                    + Math.sqrt(Math.max(0, corner * corner - perpendicular * perpendicular))
            }

            Repeater {
                model: 60
                Rectangle {
                    required property int index
                    readonly property real angle: index * Math.PI / 30
                    readonly property real dx: Math.sin(angle)
                    readonly property real dy: -Math.cos(angle)
                    readonly property real offset: dial.distance(Math.abs(dx), Math.abs(dy)) - height / 2
                    rotation: index > 30 ? 6 * index - 360 : 6 * index
                    width: dial.unit * 1.7
                    height: dial.unit * 5.6
                    radius: width / 2
                    x: (dial.width - width) / 2 + offset * dx
                    y: (dial.height - height) / 2 + offset * dy
                    color: dial.ink
                    opacity: {
                        const s = dial.secs
                        const intensity = index <= s
                            ? .4 + .58 * (index / Math.max(s, 1))
                            : .12 + .28 * ((index - s) / (60 - s))
                        return host.look?.light ? intensity : .9 * intensity
                    }
                    Behavior on opacity {
                        // Drawn every second, for as long as the desktop is seen.
                        enabled: !(host.desktopWidget && RenderingState.desktopHidden)
                        NumberAnimation { duration: ShellMotion.duration(220) }
                    }
                }
            }

            Text {
                id: reading
                text: (clock.hours % 12 || 12) + ":" + String(clock.minutes).padStart(2, "0")
                color: dial.ink
                opacity: .96
                anchors.centerIn: dial
                anchors.verticalCenterOffset: -dial.unit
                width: (dial.width - 56 * dial.unit) / stretch.xScale
                height: 80 * dial.unit
                transform: Scale {
                    id: stretch
                    xScale: .94
                    yScale: 1.14
                    origin.x: reading.width / 2
                    origin.y: reading.height / 2
                }
                font {
                    family: host.widgetData?.widgetFont || "SF Pro Display"
                    weight: Font.DemiBold
                    pixelSize: 64 * dial.unit
                    letterSpacing: -2.2 * dial.unit
                    features: ({tnum: 1})
                }
                fontSizeMode: Text.Fit
                minimumPixelSize: 10
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignHCenter
                antialiasing: true
                renderType: Text.CurveRendering
            }
        }
    }
}
