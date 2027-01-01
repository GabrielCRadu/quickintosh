import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import qs.services
import qs.startup as Startup

// The full-screen Launchpad. Its window exists only while it is open.
Scope {
    id: root
    readonly property var state: LaunchpadState
    readonly property int fadeMs: ShellMotion.duration(240)

    Connections {
        target: LaunchpadState
        function onOpenedChanged() {
            if (root.state.opened) { vanish.stop(); root.state.presented = true }
            else vanish.restart()
        }
    }
    Timer { id: vanish; interval: root.fadeMs + 16; onTriggered: root.state.presented = false }

    Loader {
        active: root.state.presented && !Startup.Gate.pending
        sourceComponent: PanelWindow {
            id: win
            screen: Quickshell.screens.find(screen => screen.name === root.state.output) ?? Quickshell.screens[0]
            anchors { top: true; bottom: true; left: true; right: true }
            exclusionMode: ExclusionMode.Ignore
            color: "transparent"
            WlrLayershell.namespace: "quickintosh:launchpad"
            WlrLayershell.layer: WlrLayer.Overlay
            WlrLayershell.keyboardFocus: root.state.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

            LaunchpadPage {
                anchors.fill: parent
                fadeMs: root.fadeMs
                pixelRatio: win.devicePixelRatio
            }

            // Anything else that opens, and a change of workspace, sends it away.
            Connections {
                target: Panels
                function onAnyOpenedChanged() { if (Panels.anyOpened) root.state.close() }
            }
            Connections {
                target: MenuCoordinator
                function onOpening() { root.state.close() }
            }
            Connections {
                target: WorkspaceOverviewState
                function onOpenedChanged() { if (WorkspaceOverviewState.opened) root.state.close() }
            }
            Connections {
                target: Quickshell
                function onScreensChanged() { if (!Quickshell.screens.some(screen => screen.name === root.state.output)) root.state.close() }
            }
            Connections {
                target: Hyprland
                function onRawEvent(event) { if (event.name === "workspacev2" || event.name === "activespecialv2") root.state.close() }
            }
        }
    }
}
