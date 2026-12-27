// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/music/contents/ui/widget/SyncedLyricsView.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).

import QtQuick
import QtQuick.Effects
import qs.services

Item {
    id: lv

    property var lines: []
    property bool synced: false
    property string status: "idle" // idle | loading | ready | missing | error
    property real currentPositionSec: 0
    property string fontFamily: ""
    property real baseFontSize: 16
    property bool blurEnabled: true
    property real activeOpacity: 1.0
    property real inactiveOpacity: 0.40
    property color textColor: "#ffffff"

    signal seekTo(real positionSec)
    signal retryLyrics()

    readonly property int _currentIndex: {
        if (!synced || !lines || lines.length === 0) return -1
        const adj = currentPositionSec + 0.2
        let idx = -1
        for (let i = 0; i < lines.length; i++) {
            const t = lines[i].time ?? lines[i].timestamp ?? 0
            const sec = t > 1000 ? t / 1000 : t
            if (sec <= adj) idx = i
            else break
        }
        return idx
    }

    property int _prevIdx: -2
    property bool _initialScrolled: false
    property bool _userScrolling: false
    readonly property int _visCount: Math.max(3, Math.floor(height / Math.max(18, baseFontSize * 2.2)))

    on_CurrentIndexChanged: {
        if (_currentIndex === _prevIdx || _currentIndex < 0) return
        _prevIdx = _currentIndex
        if (_userScrolling) { _userScrolling = false; snapTimer.stop() }
        if (!_initialScrolled) {
            _initialScrolled = true
            lyricsList.positionViewAtIndex(_currentIndex, ListView.Beginning)
            return
        }
        lyricsList.currentIndex = _currentIndex
    }
    onLinesChanged: { _prevIdx = -2; _initialScrolled = false; _userScrolling = false }

    Timer {
        id: snapTimer
        interval: 2000
        onTriggered: {
            lv._userScrolling = false
            if (lv._currentIndex >= 0) lyricsList.currentIndex = lv._currentIndex
        }
    }

    // Synced lines
    ListView {
        id: lyricsList
        anchors.fill: parent
        visible: lv.synced && lv.lines && lv.lines.length > 0
        clip: true
        spacing: Math.round(lv.baseFontSize * 0.15)
        topMargin: Math.round(lv.baseFontSize * 0.25)
        bottomMargin: Math.round(height * 0.65)
        model: lv.synced && lv.lines ? lv.lines.length : 0
        boundsBehavior: Flickable.StopAtBounds
        highlightMoveDuration: 550
        highlightRangeMode: ListView.StrictlyEnforceRange
        highlightFollowsCurrentItem: true
        highlight: Item {}

        onMovementStarted: lv._userScrolling = true
        onFlickStarted: lv._userScrolling = true
        onMovementEnded: if (lv._userScrolling) snapTimer.restart()

        delegate: Item {
            id: del
            required property int index
            width: lyricsList.width
            height: bg.height

            readonly property var entry: lv.lines[index] || ({})
            readonly property string txt: String(entry.text || "").trim()
            readonly property bool isActive: index === lv._currentIndex
            readonly property int dist: index - lv._currentIndex
            readonly property real targetOp: {
                if (lv._userScrolling) return isActive ? lv.activeOpacity : lv.inactiveOpacity * 0.65
                if (isActive) return lv.activeOpacity
                if (dist < 0) return lv.inactiveOpacity * 0.30
                const f = Math.min(1, dist / lv._visCount)
                return lv.inactiveOpacity * (1 - f * 0.80)
            }
            readonly property real blurFrac: lv.blurEnabled && dist >= 2 && !lv._userScrolling
                ? Math.min(1, (dist - 1) / (lv._visCount + 2)) : 0

            Rectangle {
                id: bg
                width: parent.width
                height: lineText.implicitHeight + Math.round(lv.baseFontSize * 0.8)
                radius: Math.round(height * 0.22)
                color: ma.containsMouse ? Qt.rgba(lv.textColor.r, lv.textColor.g, lv.textColor.b, 0.10) : "transparent"
                scale: (del.isActive ? 1.04 : 1.0) * (ma.pressed ? 0.97 : 1.0)
                transformOrigin: Item.Left
                Behavior on scale { NumberAnimation { duration: 280; easing.type: Easing.OutCubic } }

                layer.enabled: del.blurFrac > 0.01
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blurMax: 24
                    blur: del.blurFrac * 0.6
                }

                Text {
                    id: lineText
                    anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; leftMargin: 8; rightMargin: 8 }
                    text: del.txt === "" ? "♪  ♪  ♪" : del.txt
                    color: lv.textColor
                    font.family: lv.fontFamily
                    font.pixelSize: lv.baseFontSize
                    font.weight: del.isActive ? Font.Bold : Font.Medium
                    font.italic: del.txt === ""
                    wrapMode: Text.WordWrap
                }
            }

            opacity: targetOp
            Behavior on opacity { NumberAnimation { duration: 360; easing.type: Easing.OutCubic } }

            MouseArea {
                id: ma; anchors.fill: parent; hoverEnabled: true; cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const t = del.entry.time ?? del.entry.timestamp ?? 0
                    lv.seekTo(t > 1000 ? t / 1000 : t)
                }
            }
        }
    }

    // Plain lyrics fallback
    Flickable {
        anchors.fill: parent
        visible: !lv.synced && lv.lines && lv.lines.length > 0
        clip: true
        contentHeight: plainCol.implicitHeight + 24
        boundsBehavior: Flickable.StopAtBounds
        Column {
            id: plainCol; width: parent.width; spacing: 6; topPadding: 8; leftPadding: 8; rightPadding: 8
            Repeater {
                model: (!lv.synced && lv.lines) ? lv.lines : []
                delegate: Text {
                    required property var modelData
                    width: plainCol.width - 16
                    text: String(modelData.text || modelData || "")
                    color: lv.textColor; opacity: 0.85
                    font.family: lv.fontFamily; font.pixelSize: Math.max(10, Math.round(lv.baseFontSize * 0.8))
                    wrapMode: Text.WordWrap
                }
            }
        }
    }

    // Loading / missing / error states
    Text {
        anchors.centerIn: parent
        visible: lv.status === "loading"
        text: I18n.tr("Loading lyrics…")
        color: lv.textColor; opacity: 0.5
        font.family: lv.fontFamily; font.pixelSize: Math.max(11, Math.round(lv.baseFontSize * 0.8))
    }
    Text {
        anchors.centerIn: parent
        visible: (lv.status === "missing" || lv.status === "idle" || lv.status === "not-found" || lv.status === "ready") && (!lv.lines || lv.lines.length === 0)
        text: I18n.tr("No lyrics available")
        color: lv.textColor; opacity: 0.45
        font.family: lv.fontFamily; font.pixelSize: Math.max(11, Math.round(lv.baseFontSize * 0.8))
    }
    Text {
        anchors.centerIn: parent
        visible: lv.status === "error"
        text: I18n.tr("Couldn't load lyrics\nTap to retry")
        horizontalAlignment: Text.AlignHCenter
        color: lv.textColor; opacity: 0.5
        font.family: lv.fontFamily; font.pixelSize: Math.max(11, Math.round(lv.baseFontSize * 0.8))
    }
    MouseArea {
        anchors.fill: parent
        enabled: lv.status === "error"
        onClicked: lv.retryLyrics()
    }
}
