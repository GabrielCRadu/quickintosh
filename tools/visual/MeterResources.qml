pragma Singleton
import QtQuick
import Quickshell

Singleton {
    property int watchers: 0
    property int topMemoryWatchers: 0
    function watch(enable) { watchers += enable ? 1 : -1 }
    property real memoryPercent: 32
    property real storagePercent: 81
    property real cpuPercent: 23
    property real memoryTotalGb: 16
    property real memoryUsedGb: 5
    property real storageTotalGb: 500
    property real storageUsedGb: 405
    property var topMemory: [0, 1, 2, 3, 4, 5].map(i => ({
        name: i === 0 ? "A long process title that should be truncated here" : "App " + i,
        mb: [2345, 1024, 1023, 500, 71.25, 1][i]
    }))
    property bool onBattery: true
    property QtObject displayDevice: QtObject {
        property bool isLaptopBattery: true
        property real percentage: 0.84
        property int state: 2
        property int timeToFull: 810
        property int timeToEmpty: 5100
    }
    property bool connected: true
    readonly property var output: connected ? speakers : null
    property QtObject speakers: QtObject {
        property string name: "Headphones"
        property string description: "Studio speakers with a long descriptive name"
        property QtObject audio: QtObject {
            property real volume: 0.18
            property bool muted: false
        }
    }
}
