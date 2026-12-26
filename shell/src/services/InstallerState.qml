pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import "InstallReport.js" as Report

Singleton {
    id: service
    readonly property string projectUrl: "https://github.com/Quickintosh/quickintosh"
    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string shellInstallDir: home + "/.config/quickshell/quickintosh"
    readonly property string dataDir: storage("XDG_DATA_HOME", "/.local/share")
    readonly property string stateDir: storage("XDG_STATE_HOME", "/.local/state")
    readonly property string script: {
        const override = Quickshell.env("QUICKINTOSH_SETUP")
        if (override) return override
        const checkout = location.loaded ? location.text().trim() : ""
        return (checkout || Quickshell.shellDir) + "/setup.fish"
    }
    readonly property bool installed: installation.loaded
    property bool optLaunch: true
    signal pageRequested(string page)
    function requestPage(key) { pageRequested(key) }
    function storage(variable, fallback) {
        return (Quickshell.env(variable) || home + fallback) + "/quickintosh"
    }
    component Watch: FileView {
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
    }
    Watch { id: installation; path: service.shellInstallDir + "/shell.qml" }
    Watch { id: location; path: service.dataDir + "/repo" }

    readonly property var groups: [
        { name: I18n.tr("Le shell"), about: I18n.tr("Quickshell, le moteur qui fait tourner toute l'interface"),
          pkgs: ["quickshell"] },
        { name: I18n.tr("Images et liens"), about: I18n.tr("Miniatures de fonds d'écran, images, liens et dossiers utilisateur"),
          pkgs: ["imagemagick", "curl", "jq", "xdg-utils", "xdg-user-dirs"] },
        { name: I18n.tr("Captures et couleurs"), about: I18n.tr("Captures d'écran, pipette à couleurs et presse-papiers"),
          pkgs: ["grim", "slurp", "hyprpicker", "wl-clipboard"] },
        { name: I18n.tr("Contrôles système"), about: I18n.tr("Son, luminosité, médias, Bluetooth, Wi-Fi, batterie et profils d'énergie"),
          pkgs: ["pipewire", "wireplumber", "brightnessctl", "playerctl", "networkmanager", "bluez", "upower", "power-profiles-daemon"] }
    ]

    property var plan: null
    property string planError: ""
    property bool planBusy: false
    readonly property var packages: Report.summarize(plan, groups)
    readonly property var otherPkgs: packages.extra
    readonly property int missing: packages.missing

    function stateOf(pkg) {
        if (!plan) return ""
        return plan.supported ? packages.states.get(pkg) || "installed" : "manual"
    }

    // A dependency scan may be noisy. Keep only the report and last diagnostic.
    function runPlan() {
        if (planBusy) return
        planBusy = true
        plan = null
        planError = ""
        survey.payload = ""
        survey.last = ""
        survey.command = ["fish", script, "--deps-plan"]
        survey.running = true
    }

    component Job: Process {
        id: job
        signal line(string value)
        stdout: SplitParser { onRead: data => job.line(Report.plain(data)) }
        stderr: SplitParser { onRead: data => job.line(Report.plain(data)) }
    }
    Job {
        id: survey
        property string payload
        property string last
        onLine: value => {
            const text = value.trim()
            if (!text) return
            last = text
            if (text.startsWith("{")) payload = text
        }
        onExited: code => {
            service.plan = Report.readPlan(payload)
            if (!service.plan) service.planError = last || "code " + code
            service.planBusy = false
        }
    }
    Component.onCompleted: runPlan()

    property bool depsRunning: false
    property string depsLog: ""
    property string depsResult: ""
    function installDeps() {
        if (!missing || depsRunning) return
        depsLog = ""
        depsResult = ""
        depsRunning = true
        dependencies.command = ["sh", Quickshell.shellPath("tools/installer-dependencies.sh"), script]
        dependencies.running = true
    }
    Job {
        id: dependencies
        onLine: value => service.depsLog = (service.depsLog + value + "\n").slice(-12000)
        onExited: code => {
            // The stepper reads the result as soon as the busy flag clears.
            service.depsResult = Report.outcome(code)
            service.depsRunning = false
            service.runPlan()
        }
    }

    property bool busy: false
    property string runKind: ""
    property string notice: ""
    property var logLines: []
    readonly property bool logEmpty: !logLines.length
    function append(text) {
        if (text.trim()) logLines = logLines.concat({text, kind: Report.severity(text)}).slice(-401)
    }
    function dispatch(operation, args) {
        if (busy) return
        busy = true
        runKind = operation
        notice = ""
        logLines = []
        task.command = args
        task.running = true
    }
    function install() {
        const flags = ["fish", script, "--cli", "-y", "--skip-deps"]
        if (!optLaunch) flags.push("--no-launch")
        dispatch("install", flags)
    }
    function update() {
        const folder = script.slice(0, script.lastIndexOf("/"))
        dispatch("update", ["sh", "-c",
            'git -C "$1" pull --ff-only && exec fish "$2" --cli -y --skip-deps --no-launch',
            "update", folder, script])
    }
    function doctor() { dispatch("doctor", ["fish", script, "--doctor"]) }
    function uninstall() { dispatch("uninstall", ["fish", script, "--uninstall", "-y"]) }
    Job {
        id: task
        onLine: value => service.append(value)
        onExited: code => {
            service.busy = false
            if (service.runKind === "doctor") return
            const removed = service.runKind === "uninstall"
            if (code) {
                service.append(I18n.tr("! Terminé avec le code ") + code)
                service.notice = "Une erreur est survenue : voir la sortie ci-dessous."
            } else {
                service.append(I18n.tr("✓ Terminé"))
                service.notice = removed ? I18n.tr("Quickintosh a été entièrement supprimé.") : I18n.tr("Terminé.")
            }
            installation.reload()
            if (!removed) service.runPlan()
        }
    }

    readonly property string launcher: shellInstallDir + "/tools/quickintosh-start"
    function startShell() { Quickshell.execDetached(["setsid", "sh", launcher]) }
    function stopShell() {
        Quickshell.execDetached(["sh", "-c", "pkill -f '[q]uickintosh-start'; exec qs -c quickintosh kill"])
    }
    function restartShell() {
        Quickshell.execDetached(["sh", "-c",
            'qs -c quickintosh kill >/dev/null 2>&1; sleep 1; exec setsid sh "$1"', "restart", launcher])
    }
    function lockScreen() { Quickshell.execDetached(["qs", "-c", "quickintosh", "ipc", "call", "lock", "lock"]) }
    function openPath(path) { Quickshell.execDetached(["xdg-open", path]) }
}
