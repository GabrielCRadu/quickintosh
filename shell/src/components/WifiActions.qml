pragma ComponentBehavior: Bound
import QtQuick
import qs.services

// One instance per surface. A password prompt belongs to its own list.
ConnectionMenu {
    id: actions
    property var selected: null
    property string prompt: ""
    property string joining: ""
    property string leaving: ""
    property var rejected: new Set()
    readonly property bool interacting: !!selected || !!prompt
    readonly property var saved: NetworkManager.networksKnown.filter(ap => ap && !ap.active)
    readonly property var nearby: {
        const profiles = new Set(NetworkManager.networksKnown)
        return NetworkManager.networks.filter(ap => ap && !ap.active && !profiles.has(ap))
    }

    function signalImage(ap) {
        const level = ap?.strength ?? 0
        const bars = level < 25 ? 0 : level < 55 ? 33 : level < 80 ? 66 : 100
        return "wifi/nm-signal-" + bars + "-symbolic.png"
    }

    function showFor(ap, position) {
        pointerX = position.x
        pointerY = position.y
        selected = ap
    }

    function join(name, key) {
        if (!name || NetworkManager.busy) return
        prompt = ""
        joining = name
        NetworkManager.connectToNetwork(name, key)
        if (!NetworkManager.busy) joining = ""
    }

    function activate(ap) {
        if (!ap || NetworkManager.busy) return
        if (ap.active) {
            leaving = ap.ssid
            NetworkManager.disconnectFromNetwork()
            if (!NetworkManager.busy) leaving = ""
        } else if (ap.isSecure && (rejected.has(ap.ssid) || !saved.includes(ap))) {
            prompt = prompt === ap.ssid ? "" : ap.ssid
        } else {
            join(ap.ssid, "")
        }
    }

    visible: !!selected
    pointerX: 0
    pointerY: 0
    command: I18n.tr(selected?.active ? "Déconnecter" : "Connecter")
    removal: I18n.tr("Oublier ce réseau")
    removable: !!selected && NetworkManager.networksKnown.includes(selected)
    onDismissed: selected = null
    onExecute: activate(selected)
    onForget: if (removable) NetworkManager.forgetNetwork(selected.ssid)

    Connections {
        target: NetworkManager
        function onPasswordRequired(ssid) {
            actions.rejected = new Set(actions.rejected).add(ssid)
            actions.prompt = ssid
        }
        function onConnectionFailed(ssid) {
            if (actions.prompt === ssid) actions.prompt = ""
            if (actions.joining === ssid) actions.joining = ""
            actions.leaving = ""
        }
        function onBusyChanged() {
            if (!NetworkManager.busy) actions.joining = ""
        }
        function onActiveChanged() {
            actions.leaving = ""
            const ap = NetworkManager.active
            if (!ap) return
            actions.prompt = ""
            if (!actions.rejected.has(ap.ssid)) return
            const remaining = new Set(actions.rejected)
            remaining.delete(ap.ssid)
            actions.rejected = remaining
        }
        function onWifiEnabledChanged() {
            if (NetworkManager.wifiEnabled) return
            actions.selected = null
            actions.prompt = ""
        }
    }
}
