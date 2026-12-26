import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.startup as Startup
import qs.services
import qs.components.glass

PanelWindow {
    id: window
    required property bool shown
    property bool device: false
    property bool level: false
    property int deviceX: 0
    signal dismissed()
    readonly property alias plate: surface
    property alias content: body.sourceComponent

    Binding on visible { value: false; when: Startup.Gate.pending }
    screen: Quickshell.screens.find(output => output.name === Hyprland.focusedMonitor?.name)
        || Quickshell.screens[0]
    implicitWidth: level ? 372 : 324
    implicitHeight: level ? 112 : 108
    color: "transparent"
    exclusiveZone: -1
    anchors { top: true; right: true; left: window.device }
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region { item: window.level ? null : surface }
    Loader {
        id: backing
        active: !window.device
        sourceComponent: GlassBackdrop { element: "osd" }
    }
    Item {
        id: surface
        width: window.level ? 352 : 300
        height: window.level ? 72 : 54
        x: window.device ? window.deviceX - 140 : parent.width - width - 12
        y: 40
        transformOrigin: Item.TopRight
        scale: window.shown ? 1 : 0.94
        opacity: window.shown ? 1 : 0
        Behavior on scale {
            NumberAnimation {
                easing { type: Easing.OutBack; overshoot: 0.25 }
                duration: window.level ? Math.min(120, ShellMotion.fade()) : ShellMotion.duration(220)
            }
        }
        Behavior on opacity {
            NumberAnimation {
                easing.type: Easing.OutCubic
                duration: window.level ? Math.min(120, ShellMotion.fade()) : ShellMotion.duration(200)
            }
        }
        MouseArea {
            enabled: !window.level
            anchors.fill: parent
            onClicked: window.dismissed()
            cursorShape: Qt.PointingHandCursor
        }
        Loader {
            anchors.fill: parent
            sourceComponent: window.device ? menu : glass
            Component {
                id: menu
                Rectangle {
                    radius: 27
                    border.color: MenuBarMetrics.submenuBorder
                    color: MenuBarMetrics.menuFill
                }
            }
            Component {
                id: glass
                BoxGlass {
                    radius: window.level ? 24 : 27
                    color: "#30000000"
                    light: "#55ffffff"
                    rimStrength: 1.1
                    rimSize: 0.014
                    backdrop: window.glassSource
                }
            }
        }
        Loader { id: body; anchors.fill: parent }
    }
    readonly property var glassSource: backing.item
}
