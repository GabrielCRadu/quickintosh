pragma Singleton
pragma ComponentBehavior: Bound

import Quickshell
import Quickshell.Io
import QtQuick
import "NetworkSnapshot.js" as Snapshot

Singleton {
    id: root

    reloadableId: "network"

    readonly property list<AccessPoint> realNetworks: []
    readonly property list<AccessPoint> realKnown: {
        const names = new Set(savedWifi.map(entry => entry.ssid))
        return realNetworks.filter(point => names.has(point.ssid))
    }
    property bool radioEnabled: false
    property bool adapterPresent: false
    onAdapterPresentChanged: if (adapterPresent) refreshKnownNetworks()
    property string preview: ""
    readonly property bool simulating: preview !== ""
    onSimulatingChanged: if (!simulating) radioCheck.restart() // signals were ignored meanwhile
    readonly property bool wifiAvailable: simulating || adapterPresent
    // nmcli monitor can miss radio changes when there is no Wi-Fi device.
    // Both shell processes follow NetworkManager's system bus directly. The
    // monitor also reports the service itself when either of them restarts.
    Process {
        id: radioEvents
        running: true
        command: ["gdbus", "monitor", "--system", "--dest", "org.freedesktop.NetworkManager",
                  "--object-path", "/org/freedesktop/NetworkManager"]
        environment: ({ LC_ALL: "C" })
        stdout: SplitParser {
            onRead: line => {
                if (root.simulating) return
                if (line.includes("PropertiesChanged") && line.includes("'WirelessEnabled'")) {
                    const value = line.match(/'WirelessEnabled': <(true|false)>/)
                    if (value) root.radioEnabled = value[1] === "true"
                    radioCheck.restart()
                } else if (line.includes(" is owned by ")) radioCheck.restart()
            }
        }
        onExited: radioReconnect.ended()
    }
    Retry {
        id: radioReconnect
        soon: 3000
        onTriggered: radioEvents.running = true
    }
    Timer {
        id: radioCheck
        interval: 50
        onTriggered: {
            if (_wifiStatus.running) restart()
            else _wifiStatus.running = true
        }
    }
    readonly property bool wifiEnabled: simulating ? preview !== "off" : radioEnabled
    readonly property list<AccessPoint> networks: !wifiEnabled || !wifiAvailable ? [] : simulating ? samples : realNetworks
    readonly property list<AccessPoint> networksKnown: !wifiEnabled || !wifiAvailable ? [] : simulating ? samples : realKnown
    readonly property string emptyMessage: {
        const pt = I18n.lang === "pt_BR"
        if (!wifiEnabled) return I18n.tr("Wi-Fi désactivé")
        if (!wifiAvailable) return I18n.tr("Aucune carte Wi-Fi disponible")
        if (scanning) return pt ? "Procurando redes…" : "Scanning…"
        return pt ? "Nenhuma rede encontrada" : "No networks found"
    }
    readonly property list<AccessPoint> samples: [
        AccessPoint { record: root.sample("Casa_5G", 95) },
        AccessPoint { record: root.sample("Casa_2.4G", 78) },
        AccessPoint { record: root.sample("Visitantes", 54) },
        AccessPoint { record: root.sample("Apartamento_302", 28) }
    ]
    function sample(name, strength) {
        return {ssid:name, strength:strength, active:preview === name}
    }
    FileView {
        id: demo
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/quickintosh-wifi-demo"
        blockLoading: true
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: root.preview = ""
        onLoaded: {
            const name = text().trim()
            root.preview = ["off","idle"].includes(name) || root.samples.some(n => n.ssid === name) ? name : ""
        }
    }
    function selectPreview(name) {
        if (!simulating) return
        preview = name
        demo.setText(name + "\n")
    }
    readonly property AccessPoint active: networks.find(point => point.active) || null
    property string primaryLinkKind: "offline"
    readonly property bool scanning: scan.running
    readonly property bool busy: action.operation !== ""
    property bool ethernetConnected: false
    property var failures: new Map()

    function failureMessage(ssid) {
        return failures.get(ssid) || ""
    }
    function report(ssid, message) {
        if (failureMessage(ssid) === message) return
        const updated = new Map(failures)
        if (message) updated.set(ssid, message)
        else updated.delete(ssid)
        failures = updated
    }

    property string detailsSSID: ""
    property var addresses: Snapshot.addresses("")
    readonly property string detailsIPv4Method: addresses.method4
    readonly property string detailsIPv6Method: addresses.method6
    readonly property string detailsIPv4: addresses.ipv4
    readonly property string detailsIPv6: addresses.ipv6
    readonly property string detailsSubnet: addresses.subnet
    readonly property string detailsRouter: addresses.router
    readonly property bool detailsLoading: detailsSSID !== "" && (lookup.running || lookup.queued)

    function activeConnection(ssid) {
        const profile = savedWifi.find(item => item.active && item.ssid === ssid)
        return profile ? ["uuid", profile.uuid] : ["id", ssid]
    }

    function fetchConnectionDetails(ssid) {
        if (simulating || !ssid) return
        if (ssid !== detailsSSID) addresses = Snapshot.addresses("")
        detailsSSID = ssid
        lookup.queued = true
        lookup.readNext()
    }
    function clearConnectionDetails() {
        lookup.queued = false
        detailsSSID = ""
        addresses = Snapshot.addresses("")
    }
    Process {
        id: lookup
        property string requested
        property bool queued: false
        environment: ({ LC_ALL: "C" })
        function readNext() {
            if (!queued || running || requested) return
            requested = root.detailsSSID
            command = ["nmcli", "-g", "IP4.ADDRESS,IP4.GATEWAY,IP4.ROUTE,ipv4.method,IP6.ADDRESS,ipv6.method",
                       "connection", "show"].concat(root.activeConnection(requested))
            running = true
            queued = false
        }
        stdout: StdioCollector { id: details }
        onExited: code => {
            if (!queued && requested === root.detailsSSID)
                root.addresses = Snapshot.addresses(code === 0 ? details.text : "")
            requested = ""
            Qt.callLater(lookup.readNext)
        }
    }

    function renewDhcpLease(ssid) {
        if (simulating || !ssid || renew.running) return
        renew.command = ["sh", "-c", 'nmcli connection down "$@" && exec nmcli connection up "$@"',
                         "renew"].concat(activeConnection(ssid))
        renew.running = true
    }
    Process {
        id: renew
        onExited: root.fetchConnectionDetails(root.detailsSSID)
    }

    signal connectionFailed(string ssid, string reason, string message)
    signal passwordRequired(string ssid)

    function enableWifi(enabled) {
        if (simulating) return selectPreview(enabled ? "Casa_5G" : "off")
        if (_enableWifi.running) return
        _enableWifi.command = ["nmcli", "radio", "wifi", enabled ? "on" : "off"]
        _enableWifi.running = true
    }

    function connectToNetwork(ssid, password) {
        if (!ssid || busy) return
        if (simulating) return selectPreview(ssid)
        report(ssid, "")
        action.begin("join", ssid, password || "")
    }
    function disconnectFromNetwork() {
        if (busy || !active) return
        if (simulating) return selectPreview("idle")
        holdUntil = Date.now() + 300000
        manualPause.setText(String(holdUntil))
        action.begin("disconnect", active.ssid, "")
    }
    function forgetNetwork(ssid) {
        if (!ssid || busy || simulating) return
        report(ssid, "")
        action.begin("forget", ssid, "")
    }

    Process {
        id: action
        property string operation: ""
        property string network: ""
        property bool expired: false
        function begin(task, ssid, key) {
            network = ssid
            expired = false
            operation = task
            const args = ["sh", Quickshell.shellPath("services/wifi-action.sh"), task, ssid]
            command = task === "disconnect" ? args.concat(root.activeConnection(ssid)) : args
            environment = {LC_ALL: "C", QUICKINTOSH_WIFI_KEY: key}
            if (task === "join") deadline.restart()
            running = true
        }
        stderr: StdioCollector { id: diagnostics }
        onExited: code => {
            deadline.stop()
            const ssid = network
            const task = operation
            environment = {}
            network = ""
            operation = ""
            if (code !== 0 || expired) {
                const issue = Snapshot.failure(diagnostics.text, expired, text => I18n.tr(text))
                root.report(ssid, issue.message)
                if (task === "join" && issue.reason === "password") root.passwordRequired(ssid)
                else root.connectionFailed(ssid, issue.reason, issue.message)
            }
            root.refresh()
        }
    }
    Timer {
        id: deadline
        interval: 40000
        onTriggered: {
            action.expired = true
            action.running = false
        }
    }

    function refreshKnownNetworks() {
        if (!simulating && adapterPresent) profileBatch.restart()
    }
    function refresh() {
        if (simulating) return
        nearby.running = true
        refreshKnownNetworks()
    }
    function rescan() {
        if (simulating) return
        refresh()
        scan.running = true
    }

    Process {
        id: _monitor
        running: true
        command: ["@@utilLinux@@/bin/setpriv", "--pdeathsig", "TERM", "nmcli", "monitor"]
        stdout: SplitParser {
            onRead: {
                networkEventBatch.restart()
            }
        }
        onExited: _monitorRestartTimer.ended()
    }

    Timer {
        id: networkEventBatch
        interval: 180
        onTriggered: {
            root.refresh()
            _wifiStatus.running = true
            adapters.running = true
            _getPrimaryLink.running = true
            Wired.refresh()
            Hotspot.refresh()
        }
    }

    Retry {
        id: _monitorRestartTimer
        onTriggered: _monitor.running = true
    }

    Process {
        id: _wifiStatus
        running: true
        command: ["nmcli", "radio", "wifi"]
        environment: ({ LANG: "C", LC_ALL: "C" })
        stdout: StdioCollector {
            onStreamFinished: root.radioEnabled = text.trim() === "enabled"
        }
    }

    Process {
        id: _enableWifi
        onExited: {
            _wifiStatus.running  = true
            nearby.running = true
            root.refreshKnownNetworks()
        }
    }

    Process {
        id: adapters
        command: ["nmcli", "-t", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device", "status"]
        running: true
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector {
            onStreamFinished: {
                const state = Snapshot.devices(text)
                root.adapterPresent = state.wireless
                root.ethernetConnected = state.wired
            }
        }
    }

    Process {
        id: scan
        command: ["nmcli", "dev", "wifi", "list", "--rescan", "yes"]
        onExited: root.refresh()
    }

    // Reuse QObject identities and list order across scans. The page and popup
    // both keep references to selected rows while a scan is in flight.
    function updateNearby(text) {
        const pending = Snapshot.accessPoints(text)
        const stale = []
        for (let i = 0; i < realNetworks.length; ++i) {
            const point = realNetworks[i]
            const next = pending.get(point.ssid)
            if (!next) {
                stale.push(i)
                continue
            }
            pending.delete(point.ssid)
            if (Snapshot.changed(point.record, next)) point.record = next
        }
        while (stale.length) {
            const index = stale.pop()
            const removed = realNetworks[index]
            realNetworks.splice(index, 1)
            removed.destroy()
        }
        pending.forEach(entry => realNetworks.push(pointFactory.createObject(root, {record: entry})))
        refreshKnownNetworks()
    }

    Process {
        id: nearby
        command: ["nmcli", "-g", "ACTIVE,SIGNAL,FREQ,SSID,BSSID,SECURITY", "d", "w"]
        running: true
        environment: ({ LC_ALL: "C" })
        stdout: StdioCollector { onStreamFinished: root.updateNearby(text) }
    }

    readonly property var profileCommand: ["@@quickLookPython@@/bin/python3", Quickshell.shellDir + "/services/wifi_profiles.py"]
    property var savedWifi: []
    signal profilesRefreshed()
    property bool profilesReady: false
    property bool profileError: false
    Timer {
        id: profileBatch
        interval: 120
        onTriggered: {
            if (root.simulating || !root.adapterPresent) return
            if (_getKnown.running || editProfile.running) restart()
            else _getKnown.running = true
        }
    }
    readonly property bool marking: editProfile.running
    property double holdUntil: 0
    FileView {
        id: manualPause
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/quickintosh-wifi-pause"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: root.holdUntil = Number(text()) || 0
    }
    function markPersonal(uuid, personal) {
        if (simulating || marking || !savedWifi.some(p => p.uuid === uuid)) return
        editProfile.command = profileCommand.concat([personal ? "mark" : "unmark", uuid])
        editProfile.running = true
    }
    Process {
        id: editProfile
        onExited: code => {
            if (code !== 0) root.profileError = true
            root.refreshKnownNetworks()
        }
    }
    Process {
        id: _getKnown
        command: root.profileCommand
        stdout: StdioCollector {
            onStreamFinished: {
                if (root.simulating) return
                try {
                    const profiles = JSON.parse(text)
                    root.profileError = false
                    root.profilesReady = true
                    if (JSON.stringify(profiles) !== JSON.stringify(root.savedWifi)) root.savedWifi = profiles
                    root.profilesRefreshed()
                } catch (error) {
                    root.profilesReady = false
                    root.profileError = true
                }
            }
        }
    }

    component AccessPoint: QtObject {
        required property var record
        readonly property string ssid: record.ssid
        readonly property int strength: record.strength
        readonly property bool active: record.active
        readonly property string security: record.security || ""
        readonly property bool isSecure: !!security
        readonly property string bssid: record.bssid || ""
        readonly property int frequency: record.frequency || 0
    }
    Component { id: pointFactory; AccessPoint {} }
    Process {
        id: _getPrimaryLink
        running: true
        command: ["python3", Quickshell.shellDir + "/services/lock-network-status.py"]
        stdout: StdioCollector {
            onStreamFinished: {
                try { root.primaryLinkKind = JSON.parse(text).kind || "offline" }
                catch (error) { root.primaryLinkKind = "offline" }
            }
        }
    }
}
