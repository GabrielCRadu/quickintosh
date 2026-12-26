pragma Singleton
import QtQuick
import Quickshell

Singleton {
    property int listeners: 0
    property string status: "ok"
    property bool synced: true
    property var lines: [{t: 0, text: "QA 01"}, {t: 60, text: "QA 02"}, {t: 125, text: "QA 03"}]
    function watch(enable) { listeners += enable ? 1 : -1 }
    function indexAt(seconds) { return seconds < 60 ? 0 : seconds < 125 ? 1 : 2 }
}
