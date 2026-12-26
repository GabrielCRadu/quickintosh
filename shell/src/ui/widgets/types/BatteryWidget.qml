import QtQuick
import Quickshell.Services.UPower
import qs.services
import qs.ui.widgets

MeterBase {
    id: monitor
    readonly property var pack: UPower.displayDevice
    readonly property bool installed: !!pack?.isLaptopBattery
    readonly property bool powered: !UPower.onBattery || pack?.state === 1
    readonly property real charge: installed ? pack.percentage * 100 : 100
    readonly property color batteryColor: charge <= 15 ? "#ff453a" : charge <= 30 ? "#ff9f0a" : "#30d158"
    readonly property string status: !installed ? I18n.tr("Plugged in")
        : powered ? I18n.tr("Charging") : I18n.tr("On battery")
    readonly property string estimate: {
        if (!installed) return ""
        const seconds = powered ? pack.timeToFull : pack.timeToEmpty
        if (!(seconds > 0)) return ""
        const minutes = Math.round(seconds / 60)
        const prefix = minutes < 60 ? "" : Math.floor(minutes / 60) + "h "
        return prefix + minutes % 60 + "m"
    }

    // One subscription per visible widget, with process sampling only for the large view.
    readonly property bool live: visible && !isSnapshot && !!Window.window?.visible
        && Window.window.contentItem.opacity > 0
    readonly property int demand: live ? (tall ? 2 : 1) : 0
    property int held: 0
    function subscribe(next) {
        if (next === held) return
        if (!held || !next) ResourcesState.watch(next > 0)
        if (next === 2 || held === 2) ResourcesState.topMemoryWatchers += next === 2 ? 1 : -1
        held = next
    }
    Component.onCompleted: subscribe(demand)
    onDemandChanged: subscribe(demand)
    Component.onDestruction: subscribe(0)

    function usage(metric) {
        switch (metric) {
        case "cpu": return ResourcesState.cpuPercent
        case "ram": return ResourcesState.memoryPercent
        case "disk": return ResourcesState.storagePercent
        default: return charge
        }
    }
    function tone(metric) {
        switch (metric) {
        case "cpu": return "#64d2ff"
        case "ram": return "#30d158"
        case "disk": return "#ff9f0a"
        default: return batteryColor
        }
    }

    component Caption: MeterText {
        card: monitor
        horizontalAlignment: Text.AlignHCenter
    }
    component Dial: ExtraARing {
        inkColor: monitor.textColor
        lineWidth: 6 * monitor.unit
        trackColor: monitor.track
        height: width
    }
    Dial {
        visible: monitor.compact
        x: (monitor.span - 84) * .5 * monitor.unit
        y: 24 * monitor.unit
        width: 84 * monitor.unit
        glyphSize: 32 * monitor.unit
        glyph: monitor.installed ? "laptop" : "device"
        tint: monitor.batteryColor
        charging: monitor.installed && monitor.powered
        percent: monitor.charge
    }
    Caption {
        visible: monitor.compact
        text: Math.round(monitor.charge) + "%"
        y: monitor.unit * 124
        height: monitor.unit * 28
        points: 24
    }
    Caption {
        visible: monitor.compact
        text: monitor.status + (monitor.estimate ? " · " + monitor.estimate : "")
        y: monitor.unit * 154
        height: monitor.unit * 22
        subtle: true
    }

    Column {
        x: monitor.inset * monitor.unit
        y: 21 * monitor.unit
        width: monitor.inner * monitor.unit
        spacing: 12 * monitor.unit
        Repeater {
            model: monitor.wide ? ["battery", "ram", "cpu", "disk"] : []
            Item {
                id: bar
                required property string modelData
                readonly property real amount: monitor.usage(modelData)
                width: parent.width
                height: 31 * monitor.unit
                MeterText {
                    card: monitor
                    x: 0
                    anchors.verticalCenter: parent.verticalCenter
                    width: card.unit * 104
                    text: {
                        switch (bar.modelData) {
                        case "ram": return I18n.tr("Memory")
                        case "cpu": return "CPU"
                        case "disk": return I18n.tr("Storage")
                        default: return I18n.tr("Battery")
                        }
                    }
                }
                Rectangle {
                    id: rail
                    height: monitor.unit * 8.5
                    width: Math.max(0, bar.width - x - 70 * monitor.unit)
                    x: monitor.unit * 120
                    anchors.verticalCenter: parent.verticalCenter
                    color: monitor.track
                    radius: height / 2
                    Rectangle {
                        height: rail.height
                        radius: rail.radius
                        color: monitor.tone(bar.modelData)
                        property real extent: rail.width
                        width: extent * Math.min(1, Math.max(0, bar.amount / 100))
                        Behavior on extent {
                            NumberAnimation { easing.type: Easing.OutCubic; duration: ShellMotion.duration(500) }
                        }
                    }
                }
                MeterText {
                    card: monitor
                    anchors { verticalCenter: parent.verticalCenter; right: parent.right }
                    width: card.unit * 62
                    horizontalAlignment: Text.AlignRight
                    text: (bar.modelData === "battery" && monitor.installed && monitor.powered ? "\u26A1" : "")
                        + Math.round(bar.amount) + "%"
                }
            }
        }
    }

    Item {
        id: detail
        visible: monitor.demand === 2
        anchors.fill: parent
        MeterText {
            card: monitor
            text: I18n.tr("System Monitor")
            y: card.unit * 21
            height: card.unit * 30
            points: 22
        }
        Row {
            x: monitor.inset * monitor.unit
            y: monitor.unit * 62
            width: monitor.inner * monitor.unit
            height: monitor.unit * 108
            Repeater {
                // Refresh the four canvas textures together when a reading changes.
                model: detail.visible ? ["battery", "cpu", "ram", "disk"].map(key => ({
                    key: key, reading: monitor.usage(key), tint: monitor.tone(key)
                })) : []
                Item {
                    id: metric
                    required property var modelData
                    width: parent.width / 4
                    height: parent.height
                    Dial {
                        x: (metric.width - width) / 2
                        width: monitor.unit * 80
                        valueSize: monitor.unit * 19
                        percent: metric.modelData.reading
                        tint: metric.modelData.tint
                    }
                    Caption {
                        x: 0
                        width: metric.width
                        y: monitor.unit * 84
                        height: monitor.unit * 20
                        points: 15
                        subtle: true
                        text: {
                            switch (metric.modelData.key) {
                            case "cpu": return I18n.tr("CPU")
                            case "ram": return I18n.tr("RAM")
                            case "disk": return I18n.tr("DISK")
                            default: return I18n.tr("BAT")
                            }
                        }
                    }
                }
            }
        }
        MeterText {
            card: monitor
            text: I18n.tr("Top Memory Users")
            y: card.unit * 182
            height: card.unit * 24
            points: 17
        }
        Column {
            x: monitor.inset * monitor.unit
            y: monitor.unit * 212
            width: monitor.inner * monitor.unit
            Repeater {
                model: detail.visible ? ResourcesState.topMemory.slice(0, 5) : []
                Item {
                    id: process
                    required property int index
                    required property var modelData
                    height: monitor.unit * 34
                    width: parent.width
                    Rectangle {
                        visible: process.index !== 0
                        color: monitor.ink(.16, .12)
                        height: 1
                        width: process.width
                    }
                    MeterText {
                        card: monitor
                        x: 0
                        width: used.x - 10 * card.unit
                        anchors.verticalCenter: parent.verticalCenter
                        font.weight: Font.Medium
                        text: process.modelData.name
                    }
                    MeterText {
                        id: used
                        card: monitor
                        anchors { right: parent.right; verticalCenter: parent.verticalCenter }
                        width: implicitWidth
                        subtle: true
                        text: {
                            const amount = process.modelData.mb
                            return amount < 1024 ? amount.toFixed(1) + " MB" : (amount / 1024).toFixed(2) + " GB"
                        }
                    }
                }
            }
        }
        MeterText {
            card: monitor
            subtle: true
            height: card.unit * 22
            y: (card.depth - 45) * card.unit
            text: monitor.status + " · " + (monitor.estimate || "—")
        }
    }
}
