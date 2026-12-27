import QtQuick
import Quickshell
import qs.services

// Let the grid choose the return transition before any geometry or content bindings reset.
Scope {
    id: root
    property bool opened: false
    property bool busy: false
    property bool contentReady: false
    signal returning()

    onOpenedChanged: {
        if (opened) {
            busy = true
            contentTimer.restart()
        } else {
            returning()
            contentTimer.stop()
            contentReady = false
            busy = false
        }
    }
    Timer { id: contentTimer; interval: Math.min(60, ShellMotion.spatial(0.45)); onTriggered: root.contentReady = root.opened }
}
