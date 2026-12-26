import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Services.UPower
import qs.rosa.services as Rosa
import qs.services

Scope {
    id: root
    property bool _ready: false
    property bool isShowing: false
    property string title: I18n.tr("Batterie")
    property real percent
    property bool plugged: false
    property int announced: -1
    readonly property var laptop: UPower.devices.values.find(device => device.isLaptopBattery) || null
    readonly property bool island: ShellConfig.options.topbar.islandProvider === "rosa"
        && ShellConfig.options.topbar.notchVisible && Rosa.IslandConfig.s("enabled") && Rosa.IslandConfig.on("power")

    onLaptopChanged: announced = -1
    Timer { running: true; interval: 5000; onTriggered: root._ready = true }
    Timer {
        interval: 60000
        running: root._ready && !!root.laptop
        repeat: true
        onTriggered: root.update(false)
    }
    Connections {
        target: root.laptop
        function onPercentageChanged() { root.update(false) }
        function onStateChanged() { root.update(true) }
    }

    function reached(value, charging) {
        const levels = charging ? [80, 100] : [5, 10, 15, 20]
        const match = levels.find(n => Math.abs(n - value) <= 0.5)
        if (match === undefined) {
            if (Math.abs(value - announced) > 3) announced = -1
            return false
        }
        if (match === announced) return false
        announced = match
        return true
    }

    function update(force) {
        if (!_ready || !laptop) return
        const charging = [UPowerDeviceState.Charging, UPowerDeviceState.FullyCharged].includes(laptop.state)
        const value = 100 * laptop.percentage
        if (!force && !reached(value, charging)) return
        plugged = charging
        show(I18n.tr("Batterie"), value)
    }

    function show(label, value) {
        title = label
        percent = value
        if (island) return
        release.stop()
        _panelLoader.active = true
        isShowing = true
    }

    function dismiss() {
        isShowing = false
        release.restart()
    }
    IpcHandler {
        target: "batteryOSD"
        function testShow(): void {
            root.show(root.laptop?.model || I18n.tr("Batterie"), root.laptop ? root.laptop.percentage * 100 : 50)
        }
    }
    Timer { id: release; interval: 220; onTriggered: _panelLoader.active = false }
    Loader {
        id: _panelLoader
        active: false
        sourceComponent: IndicatorPanel {
            WlrLayershell.namespace: "quickshell:batteryosd"
            shown: root.isShowing
            onDismissed: root.dismiss()
            content: ChargeReadout {
                title: root.title
                value: root.percent
                plugged: root.plugged
            }
        }
    }
}
