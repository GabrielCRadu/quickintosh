pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import qs.services
import "../launchpad/LaunchpadModel.js" as Model

// The full-screen Launchpad: whether it is open, and the order of its applications.
Singleton {
    id: root
    readonly property bool chosen: ShellConfig.options.launchpad.style === "classic"
    property bool opened: false
    // Still seen while it fades out.
    property bool presented: false
    // The screen it opened on. It stays there when another one takes the focus.
    property string output: ""
    property bool raiseDock: false
    property bool folderOpen: false
    // Height or width that the Dock takes from its edge, set by the Dock itself.
    property real dockExtent: 0

    property var pages: []
    property var fresh: []
    readonly property string path: Quickshell.env("HOME") + "/.config/quickintosh/core/launchpad.json"
    // Nothing is read before Launchpad opens for the first time.
    property bool used: false
    FileView {
        id: file
        path: root.used ? root.path : ""
        blockLoading: true
        printErrors: false
    }

    function open() {
        if (opened || SettingsPreferences.locked || !Hyprland.focusedMonitor) return
        if (!used) {
            used = true
            const saved = Model.read(file.text())
            pages = saved.pages
            fresh = saved.fresh
        }
        WorkspaceOverviewState.close()
        Panels.closeMenus()
        output = Hyprland.focusedMonitor.name
        opened = true
    }
    property var pending: null
    function close() { opened = false }
    // A layer that closes gives the focus back to the window before it, so what moves the focus waits for it.
    function closeThen(action) {
        pending = action
        close()
    }
    function toggle() { if (opened) close(); else open() }
    onPresentedChanged: {
        if (presented) return
        raiseDock = false
        const action = pending
        pending = null
        if (action) action()
    }

    function save(next, freshIds) {
        pages = next
        if (freshIds) fresh = freshIds
        file.setText(Model.write(pages, fresh))
    }
    // Applications installed since the last time, marked as new except when all of them are.
    function welcome(apps) {
        const first = !pages.length, added = Model.add(pages, apps)
        if (added.fresh.length) save(added.pages, first ? [] : fresh.concat(added.fresh))
    }
    function launched(id) { if (fresh.includes(id)) save(pages, fresh.filter(other => other !== id)) }

    Connections {
        target: SettingsPreferences
        function onLockedChanged() { if (SettingsPreferences.locked) root.close() }
    }
    Connections {
        target: ShellConfig.options.launchpad
        // Settings is another process: it counts the requests instead of calling.
        function onResetsChanged() {
            if (!ShellConfig.ready) return
            root.close()
            root.used = true
            root.save([], [])
        }
    }
}
