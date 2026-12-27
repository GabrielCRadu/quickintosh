pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Effects
import Quickshell
import qs.services

Item {
    id: navigation

    required property var history
    required property int position
    property bool canBack: false
    property bool canForward: false
    property bool scrolling: false
    property ShaderEffectSource backdrop: null
    signal back()
    signal forward()
    signal jump(int index)

    implicitHeight: 36
    implicitWidth: 2 * 37
    readonly property var accessibility: SettingsPreferences.accessibility
    readonly property bool animate: !accessibility.reduceMotion
    readonly property bool solid: accessibility.reduceTransparency || accessibility.increaseContrast
    readonly property bool light: Theme.isLight

    Rectangle {
        objectName: "settings-history-fill"
        anchors.fill: parent
        color: navigation.light ? "white" : "#2c2c2c"
        radius: height * 0.5
        border { width: navigation.light ? 1 : 0; color: "#c0ffffff" }
        layer.enabled: !navigation.solid
        layer.effect: MultiEffect {
            blurMax: 16
            shadowEnabled: true
            shadowVerticalOffset: 2
            shadowBlur: 0.55
            shadowOpacity: navigation.light ? 0.055 : 0.16
        }
    }

    ShaderEffect {
        objectName: "settings-history-glass"
        anchors.fill: parent
        property var source: navigation.backdrop
        property vector2d stripSize: Qt.vector2d(source?.width ?? 1, source?.height ?? 1)
        property vector4d region: {
            const origin = source ? navigation.parent.mapToItem(source, navigation.x, navigation.y) : Qt.point(0, 0)
            return Qt.vector4d(origin.x, origin.y, width, height)
        }
        property real fadeStart: 0
        property real lens: 1
        property real rimLight: navigation.light ? 1 : 0
        vertexShader: Quickshell.shellDir + "/assets/shaders/grxframe.vert.qsb"
        fragmentShader: Quickshell.shellDir + "/assets/shaders/settings-glass.frag.qsb"
        visible: !navigation.solid && !!source?.sourceItem && opacity > 0
        opacity: navigation.scrolling && source && !navigation.solid ? 1 : 0
        Behavior on opacity {
            enabled: navigation.animate && !navigation.solid && !!navigation.backdrop
            NumberAnimation { duration: 110; easing.type: Easing.OutCubic }
        }
    }

    Rectangle {
        width: 1
        height: 20
        anchors.centerIn: parent
        color: navigation.light ? "#10000000" : "#1affffff"
    }

    // Keep the tab order fixed even when the available destinations change.
    Item {
        anchors.fill: parent
        HistoryButton {
            objectName: "settings-back"
            step: -1
            enabled: navigation.canBack
            Accessible.name: I18n.tr("Back")
            onNavigate: navigation.back()
        }
        HistoryButton {
            objectName: "settings-forward"
            step: 1
            x: width
            enabled: navigation.canForward
            Accessible.name: I18n.tr("Forward")
            onNavigate: navigation.forward()
        }
    }

    component HistoryButton: AbstractButton {
        id: control

        required property int step
        signal navigate()
        property bool choosing: false
        readonly property bool next: step > 0
        width: navigation.width * 0.5
        height: navigation.height
        hoverEnabled: true
        focusPolicy: Qt.TabFocus
        onPressed: choosing = false
        onPressAndHold: {
            choosing = true
            menu.open()
        }
        Keys.onDownPressed: menu.open()
        onClicked: if (!choosing) navigate()

        background: Item {
            Rectangle {
                anchors { fill: parent; margins: 2 }
                radius: height * 0.5
                border { color: Theme.accent; width: control.visualFocus ? 2 : 0 }
                color: {
                    if (!control.enabled) return "transparent"
                    if (control.down) return navigation.light ? "#25000000" : "#36ffffff"
                    if (control.hovered) return navigation.light ? "#10000000" : "#1bffffff"
                    return "transparent"
                }
                Behavior on color {
                    enabled: control.enabled && navigation.animate
                    ColorAnimation {
                        easing.type: Easing.OutCubic
                        duration: control.down ? 80 : (control.hovered ? 120 : 150)
                    }
                }
            }
        }
        contentItem: Item {
            Image {
                width: 9
                height: 15
                anchors.centerIn: parent
                source: Quickshell.shellDir + "/assets/icons/settings-png/history-chevron.png"
                mirror: control.next
                opacity: control.enabled ? 1 : (navigation.light ? 0.36 : 0.3)
                layer.enabled: navigation.light
                layer.effect: MultiEffect { colorization: 1; colorizationColor: "#505050" }
            }
        }
        Menu {
            id: menu
            parent: control
            y: control.height + 5
            width: 240
            padding: 5
            property int destinations: 0
            onAboutToShow: {
                const end = control.next ? navigation.history.length - 1 : 0
                destinations = Math.max(0, (end - navigation.position) * control.step)
            }
            onClosed: destinations = 0
            background: Rectangle {
                color: MenuBarMetrics.submenuFill
                border.color: MenuBarMetrics.submenuBorder
                radius: 12
            }
            Instantiator {
                model: menu.destinations
                onObjectAdded: (index, entry) => menu.insertItem(index, entry)
                onObjectRemoved: (index, entry) => menu.removeItem(entry)
                delegate: MenuItem {
                    id: entry
                    required property int index
                    readonly property int targetIndex: navigation.position + control.step * (1 + index)
                    implicitHeight: 32
                    text: SettingsCatalog.page(navigation.history[targetIndex])?.title || ""
                    onTriggered: navigation.jump(targetIndex)
                    background: Rectangle {
                        radius: 7
                        color: entry.highlighted ? Theme.accent : "transparent"
                    }
                    contentItem: Text {
                        verticalAlignment: Text.AlignVCenter
                        elide: Text.ElideRight
                        text: entry.text
                        font { family: "SF Pro Text"; pixelSize: 13 }
                        color: entry.highlighted ? (Theme.luma(Theme.accent) > 0.58 ? "#161616" : "white") : Theme.textPrimary
                    }
                }
            }
        }
    }
}
