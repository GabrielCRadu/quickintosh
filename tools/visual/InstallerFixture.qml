pragma Singleton
import QtQuick

QtObject {
    readonly property string script: "/repo/setup.fish"
    readonly property string projectUrl: "https://example.invalid/quickintosh"
    readonly property string dataDir: "/data"
    readonly property string stateDir: "/state"
    property bool installed: false
    property bool busy: false
    property string runKind: ""
    property string notice: ""
    property var logLines: []
    readonly property bool logEmpty: !logLines.length
    property string action: ""
    function openPath(path) { action = path }
    function doctor() { action = "doctor" }
    function update() { action = "update" }
    property bool planBusy: false
    property var plan: null
    property int missing: 2
    property string depsLog: ""
    property string depsResult: ""
    property bool depsRunning: false
    property var groups: [{name: "System", pkgs: ["installed", "skipped", "alpha", "beta"]},
                          {name: "Desktop", pkgs: ["package-with-a-long-name-".repeat(4)]}]
    function stateOf(name) { return name }
    function installDeps() { action = "install"; depsRunning = true }
}
