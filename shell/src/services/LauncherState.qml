pragma Singleton

import Quickshell
import Quickshell.Hyprland
import QtQuick

Singleton {
    id: root

    property string pendingAction: ""
    signal requested()

    // Every way to Launchpad comes here, for either of its two styles.
    function openApplications() {
        if (LaunchpadState.chosen) { LaunchpadState.toggle(); return }
        root.pendingAction = "applications"
        root.requested()
    }
}
