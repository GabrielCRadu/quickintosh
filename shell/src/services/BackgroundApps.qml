pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.SystemTray as TrayService
import qs.services

// Applications that keep running as a service, with neither a window nor a tray icon to show it.
// The system tray gives each of them an icon with Open and Quit.
Singleton {
    id: root

    // `viewers`: applications that show what the service does, the first installed one is opened.
    readonly property var known: [{
        id: "docker", name: "Docker", icon: "docker.svg",
        units: ["docker.service", "docker.socket"],
        viewers: ["docker-desktop", "io.podman_desktop.PodmanDesktop", "podman-desktop"],
        question: "Stopping Docker will stop all running containers.", stop: "Stop Docker", failure: "Could not stop Docker"
    }]
    property var running: ({})
    // Its own tray icon, as Docker Desktop's, takes the place of this one.
    readonly property var apps: known.filter(app => running[app.id] && !TrayService.SystemTray.items.values.some(item =>
        [item.id, item.title, item.iconName].some(text => String(text || "").toLowerCase().split(/[^a-z0-9]+/).includes(app.id))))

    function note(id, scope, active) {
        const now = active ? scope : running[id] === scope ? "" : running[id] || ""
        if (now !== (running[id] || "")) running = Object.assign({}, running, {[id]: now})
    }
    function viewer(app) {
        for (const id of app.viewers) {
            const entry = DesktopEntries.applications.values.find(entry => entry.id === id)
            if (entry) return entry
        }
        return null
    }
    // systemctl asks for the password in the system's own dialog when it is needed.
    function stop(app) {
        if (stopping.running) return
        stopping.app = app
        stopping.command = ["systemctl", ...(running[app.id] === "user" ? ["--user"] : []), "stop", ...app.units]
        stopping.running = true
    }

    Process {
        id: stopping
        property var app: null
        stderr: StdioCollector { id: problem }
        onExited: code => {
            if (code !== 0) Quickshell.execDetached(["notify-send", "-a", "Quickintosh", I18n.tr(app.failure), problem.text.trim()])
        }
    }

    // systemd keeps this small file for each active service: reading it starts no program.
    readonly property string cgroups: "/sys/fs/cgroup"
    readonly property string userId: String(Quickshell.env("XDG_RUNTIME_DIR") || "").split("/").pop()
    readonly property bool watched: ShellConfig.options.topbar.showSystemTray
    onWatchedChanged: if (!watched) running = ({})
    Variants {
        id: services
        model: root.watched ? [].concat(...root.known.map(app => [
            {id: app.id, scope: "system", path: root.cgroups + "/system.slice/" + app.units[0]},
            {id: app.id, scope: "user", path: root.cgroups + "/user.slice/user-" + root.userId + ".slice/user@" + root.userId + ".service/app.slice/" + app.units[0]}
        ])) : []
        FileView {
            required property var modelData
            path: modelData.path + "/cgroup.events"
            printErrors: false
            onLoaded: root.note(modelData.id, modelData.scope, /^populated 1$/m.test(text()))
            onLoadFailed: root.note(modelData.id, modelData.scope, false)
        }
    }
    Timer {
        interval: 5000
        repeat: true
        running: root.watched
        onTriggered: services.instances.forEach(service => service.reload())
    }
}
