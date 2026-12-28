import qs.startup as Startup
import qs as PadUI
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.services
import qs.components

// Open and Quit. Quit says what stopping the service does and asks once more.
PanelWindow {
    Binding on visible { when: Startup.Gate.pending; value: false }

    id: root
    required property var app
    required property real anchorX
    property bool asking: false
    readonly property var viewer: BackgroundApps.viewer(app)
    signal closeRequested()
    Component.onCompleted: StatusMenuState.activate(root)
    Component.onDestruction: StatusMenuState.release(root)
    anchors { left: true; right: true; top: true; bottom: true }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "quickshell:statusmenu"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    Shortcut { sequence: "Escape"; onActivated: root.closeRequested() }
    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.AllButtons
        onClicked: root.closeRequested()
    }
    BackgroundEffect.blurRegion: Region { item: MenuBarMetrics.blurMenus ? panel : null; radius: 12 }

    Rectangle {
        id: panel
        objectName: "background-app-menu"
        x: Math.max(8, Math.min(root.width - width - 8, root.anchorX - width / 2))
        y: MenuBarMetrics.panelTop
        width: Math.min(root.width - 16, MenuBarMetrics.menuWidth(rows, 180, 320))
        height: rows.height + 12
        radius: 12
        color: MenuBarMetrics.menuFill
        border.color: MenuBarMetrics.menuBorder
        border.width: 1
        RectangularShadow {
            visible: !MenuBarMetrics.glassEnabled
            anchors.fill: parent; z: -1; radius: 12; blur: 22; offset.y: 6; color: "#59000000"
        }
        PadUI.ControllerScope {
            area: "tray"
            scope: panel
            priority: 80
            active: root.visible
            onDismissed: root.closeRequested()
        }
        MouseArea { anchors.fill: parent; acceptedButtons: Qt.AllButtons }
        Column {
            id: rows
            x: 6; y: 6
            width: parent.width - 12
            CFText {
                leftPadding: 10; rightPadding: 10; topPadding: 5; bottomPadding: 5
                width: rows.width
                text: root.asking ? I18n.tr(root.app.question) : root.app.name
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                font.pixelSize: 13
                font.weight: Font.DemiBold
                color: Theme.textPrimary
            }
            Item {
                width: rows.width; height: 9
                Rectangle { anchors.centerIn: parent; width: parent.width - 12; height: 1; color: MenuBarMetrics.menuBorder }
            }
            MenuRow {
                objectName: "background-app-open"
                visible: !root.asking && !!root.viewer
                label: I18n.tr("Open")
                onTriggered: { root.viewer.execute(); root.closeRequested() }
            }
            MenuRow {
                objectName: "background-app-quit"
                visible: !root.asking
                label: I18n.tr("Quit")
                onTriggered: root.asking = true
            }
            MenuRow {
                objectName: "background-app-cancel"
                visible: root.asking
                label: I18n.tr("Cancel")
                onTriggered: root.closeRequested()
            }
            MenuRow {
                objectName: "background-app-stop"
                visible: root.asking
                label: I18n.tr(root.app.stop)
                onTriggered: { BackgroundApps.stop(root.app); root.closeRequested() }
            }
        }
    }

    component MenuRow: Item {
        id: row
        property string label
        signal triggered()
        width: rows.width
        implicitWidth: caption.implicitWidth + 20
        height: MenuBarMetrics.menuRowHeight
        Rectangle {
            anchors.fill: parent; radius: 6
            color: hit.containsMouse ? MenuBarMetrics.menuHighlight : "transparent"
            Behavior on color { ColorAnimation { duration: ShellMotion.duration(80) } }
        }
        CFText {
            id: caption
            anchors { left: parent.left; leftMargin: 10; right: parent.right; rightMargin: 10; verticalCenter: parent.verticalCenter }
            text: row.label
            textFormat: Text.PlainText
            elide: Text.ElideRight
            font.pixelSize: 13
            color: hit.containsMouse ? "white" : Theme.textPrimary
        }
        MouseArea {
            id: hit
            anchors.fill: parent; hoverEnabled: true
            onClicked: padActivate()
            function padActivate() { row.triggered() }
        }
    }
}
