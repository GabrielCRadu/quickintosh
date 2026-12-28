import QtQuick
import Quickshell
import qs.components
import qs.services

// The tray icon of an application that runs in the background without one of its own.
MouseArea {
    id: root
    required property var app
    property var hostWindow: null
    property bool menuOpen: false
    objectName: "background-app-" + app.id
    implicitWidth: MenuBarMetrics.controlButtonWidth
    implicitHeight: MenuBarMetrics.controlHeight
    acceptedButtons: Qt.LeftButton | Qt.RightButton
    Accessible.role: Accessible.Button
    Accessible.name: app.name
    onClicked: menuOpen = !menuOpen

    Connections {
        target: WorkspaceWatcher
        function onChanged() { root.menuOpen = false }
    }
    TrayIcon {
        anchors.centerIn: parent
        width: MenuBarMetrics.controlIconSize
        height: MenuBarMetrics.controlIconSize
        source: Qt.resolvedUrl(root.app.icon)
        foreground: TopBarStyle.colorFor(root.hostWindow?.screen || QsWindow.window?.screen, "right")
    }
    Loader {
        active: root.menuOpen
        sourceComponent: BackgroundAppMenu {
            app: root.app
            anchorX: root.mapToItem(null, root.width / 2, 0).x
            screen: root.hostWindow?.screen || root.QsWindow.window.screen
            onCloseRequested: root.menuOpen = false
        }
    }
}
