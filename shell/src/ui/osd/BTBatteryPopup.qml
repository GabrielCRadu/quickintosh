import qs.services
import QtQuick
import Quickshell
import Quickshell.Wayland

Scope {
    id: root
    property string deviceName
    property real pct: -1
    property bool isCharging: false
    property bool _isAirpods: false
    property int xPos
    property bool _visible: false

    function toggle() {
        if (_visible) return dismiss()
        release.stop()
        _panelLoader.active = true
        _visible = true
        expiry.restart()
    }

    function dismiss() {
        expiry.stop()
        _visible = false
        release.restart()
    }

    Timer { id: expiry; interval: 4000; onTriggered: root.dismiss() }
    Timer { id: release; interval: 220; onTriggered: _panelLoader.active = false }

    Loader {
        id: _panelLoader
        active: false
        sourceComponent: IndicatorPanel {
            id: popup
            BackgroundEffect.blurRegion: Region {
                item: MenuBarMetrics.blurMenus ? popup.plate : null
                radius: 27
            }
            WlrLayershell.namespace: "quickshell:btbattery"
            shown: root._visible
            device: true
            deviceX: root.xPos
            onDismissed: root.dismiss()
            content: ChargeReadout {
                accessory: true
                earbuds: root._isAirpods
                title: root.deviceName
                value: root.pct
            }
        }
    }
}
