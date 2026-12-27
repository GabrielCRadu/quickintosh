// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/music/contents/ui/main.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// Adapted for Quickshell / Quickintosh using MprisState, LyricsState, existing notch SVG
// icons (no Apple assets), and bundled SIL OFL DM Sans.

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import qs.services

WidgetBase {
    id: host
    fullBleed: true

    property Item backdropSource: null
    property Item backdropRoot: null
    property bool mirrorBackdropY: true
    property string shaderDirOverride: ""

    readonly property string themeStyle: host.look ? host.look.theme : "glass"
    readonly property bool isGlass: host.look ? host.look.glass : true
    readonly property bool isSolidMode: themeStyle === "light" || themeStyle === "dark"
    readonly property bool isLight: host.look ? host.look.light : false

    // Album-art color sampling via Quickintosh's shared AlbumSamples singleton
    property var _artProbe: null
    readonly property color _rawSample: _artProbe?.sample ?? "transparent"
    readonly property bool _hasTint: host.artUrl !== "" && _rawSample.a > 0
    readonly property color _sampledTint: _hasTint
        ? Qt.hsla(Math.max(0, _rawSample.hslHue), Math.min(_rawSample.hslSaturation, 0.50), Math.min(_rawSample.hslLightness, 0.30), 1.0)
        : ((host.isGlass && host.isLight) ? "#ffffff" : "#000000")
    readonly property color solidBgTop: _hasTint
        ? Qt.hsla(Math.max(0, _rawSample.hslHue), Math.max(_rawSample.hslSaturation, 0.30), 0.15 + _rawSample.hslLightness * 0.35, 1.0)
        : "#1A1B1E"
    readonly property color solidBgBot: _hasTint
        ? Qt.hsla(Math.max(0, _rawSample.hslHue), Math.max(_rawSample.hslSaturation, 0.25), 0.06 + _rawSample.hslLightness * 0.20, 1.0)
        : "#0E0F11"
    readonly property color glassTint: host.isGlass && host._hasTint
        ? host._sampledTint
        : ((host.isGlass && host.isLight) ? "#ffffff" : "#000000")
    readonly property bool _darkScrim: host.lyricsActive && host._layout === "tallwide"
    readonly property color fgColor: (host.isGlass && host.isLight && !host._hasTint && !host._darkScrim) ? "#1A1B1E" : "#ffffff"
    readonly property color secColor: (host.isGlass && host.isLight && !host._hasTint && !host._darkScrim) ? Qt.rgba(0.1, 0.1, 0.12, 0.58) : Qt.rgba(1, 1, 1, 0.60)

    readonly property bool lyricsBlur: host.widgetData?.lgLyricsBlur !== false
    readonly property bool lyricsShowTitle: host.widgetData?.lgLyricsShowTitle !== false
    readonly property real lyricsActiveOp: (host.widgetData?.lgLyricsActiveOpacity ?? 100) / 100
    readonly property real lyricsInactiveOp: (host.widgetData?.lgLyricsInactiveOpacity ?? 40) / 100

    function _syncArtProbe() {
        if (typeof AlbumSamples === "undefined") return
        if (host._artProbe) { AlbumSamples.release(host._artProbe, host); host._artProbe = null }
        if (host.visible && host.artUrl !== "") host._artProbe = AlbumSamples.acquire(host.artUrl, host)
    }
    onArtUrlChanged: host._syncArtProbe()
    onVisibleChanged: host._syncArtProbe()

    FontLoader {
        id: dmSans
        source: Qt.resolvedUrl("../../../assets/fonts/creative/dmsans/DMSans[opsz,wght].ttf")
    }
    readonly property bool hasUserFont: !!(host.widgetData?.widgetFont && host.widgetData.widgetFont.length > 0)
    readonly property string fontName: hasUserFont ? host.widgetData.widgetFont : dmSans.name

    // MprisState bindings
    readonly property bool hasPlayer: typeof MprisState !== "undefined" && MprisState.hasPlayer
    readonly property bool isPlaying: typeof MprisState !== "undefined" && MprisState.isPlaying
    readonly property string trackTitle: hasPlayer && MprisState.trackTitle ? MprisState.trackTitle : I18n.tr("Not Playing")
    readonly property string trackArtist: hasPlayer ? (MprisState.trackArtist || "") : I18n.tr("Play something to see it here")
    readonly property string artUrl: hasPlayer ? (MprisState.artUrl || "") : ""
    readonly property real trackPos: hasPlayer ? MprisState.position : 0
    readonly property real trackLen: hasPlayer ? MprisState.length : 0
    readonly property real progress: trackLen > 0 ? Math.max(0, Math.min(1, trackPos / trackLen)) : 0
    readonly property bool canPrev: hasPlayer && MprisState.canGoPrevious
    readonly property bool canNext: hasPlayer && MprisState.canGoNext

    property bool lyricsActive: false
    onLyricsActiveChanged: {
        if (typeof LyricsState !== "undefined" && LyricsState.watch) LyricsState.watch(host.lyricsActive)
    }
    Component.onCompleted: {
        if (typeof MprisState !== "undefined" && MprisState.watchPosition) MprisState.watchPosition(true)
        host._syncArtProbe()
    }
    Component.onDestruction: {
        if (typeof MprisState !== "undefined" && MprisState.watchPosition) MprisState.watchPosition(false)
        if (host.lyricsActive && typeof LyricsState !== "undefined" && LyricsState.watch) LyricsState.watch(false)
        if (host._artProbe && typeof AlbumSamples !== "undefined") AlbumSamples.release(host._artProbe, host)
    }

    function fmtSec(sec) {
        if (!Number.isFinite(sec) || sec < 0) return "0:00"
        const s = Math.floor(sec)
        const m = Math.floor(s / 60)
        return m + ":" + String(s % 60).padStart(2, "0")
    }

    readonly property real _ar: host.width / Math.max(1, host.height)
    readonly property string _layout: _ar >= 3.0 ? "bar"
        : _ar >= 1.5 ? "wide"
        : (_ar <= 0.85 && host.height >= host.width * 1.45) ? "tallwide"
        : "square"

    LgLiquidGlass {
        id: glass
        anchors.fill: parent
        visible: host.themeStyle !== "transparent"
        widgetConfig: host.widgetData
        desktopWidget: host.desktopWidget
        backdropSource: host.backdropSource
        backdropRoot: host.backdropRoot
        mirrorBackdropY: host.mirrorBackdropY
        shaderDir: host.shaderDirOverride.length > 0 ? host.shaderDirOverride : (Quickshell.shellDir + "/assets/shaders/lg-glass/")
        tint: host.glassTint
        tintAlpha: host.isGlass && host._hasTint
            ? Math.max((host.widgetData?.lgTintAlpha ?? 5) / 100, 0.15)
            : ((host.widgetData?.lgTintAlpha ?? 5) / 100)
        fallbackOpacity: (host.isGlass && host.isLight) ? 0.72 : 0.55
        solidMode: host.isSolidMode
        solidColor: host.solidBgTop
        solidColorBottom: host.solidBgBot
        overlayDarken: host.lyricsActive && host._layout === "tallwide"
            ? Qt.vector4d(host.solidBgBot.r, host.solidBgBot.g, host.solidBgBot.b, 0.55) : Qt.vector4d(0, 0, 0, 0)
    }

    component TintedSvg: Item {
        property url source: ""
        property color color: host.fgColor
        Image {
            id: raw; anchors.fill: parent; source: parent.source
            fillMode: Image.PreserveAspectFit; smooth: true; visible: false
            sourceSize: Qt.size(Math.max(16, width * 2), Math.max(16, height * 2))
        }
        MultiEffect { anchors.fill: parent; source: raw; colorization: 1.0; colorizationColor: parent.color }
    }

    component ArtBox: Rectangle {
        property real cr: 12
        radius: cr
        color: Qt.rgba(1, 1, 1, 0.12)
        clip: true
        TintedSvg {
            visible: host.artUrl === ""
            anchors.centerIn: parent
            width: parent.width * 0.44; height: width
            source: Qt.resolvedUrl("../../../assets/icons/notch/music.svg")
            color: host.secColor
        }
        Image {
            id: artImg
            anchors.fill: parent
            visible: host.artUrl !== ""
            source: host.artUrl
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            smooth: true
            layer.enabled: true
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: artMask
            }
        }
        Rectangle { id: artMask; anchors.fill: parent; radius: parent.cr; visible: false; layer.enabled: true }
    }

    component CtrlBtn: Item {
        property url icon: ""
        property bool activeBtn: true
        property real iconFrac: 0.52
        signal clicked()
        opacity: activeBtn ? (ma.pressed ? 0.55 : (ma.containsMouse ? 0.85 : 1.0)) : 0.35
        TintedSvg {
            anchors.centerIn: parent
            width: parent.width * parent.iconFrac; height: width
            source: parent.icon; color: host.fgColor
        }
        MouseArea {
            id: ma; anchors.fill: parent; hoverEnabled: true; enabled: parent.activeBtn
            cursorShape: Qt.PointingHandCursor
            onClicked: parent.clicked()
        }
    }

    // ── Bar Layout ───────────────────────────────────────────────
    RowLayout {
        visible: host._layout === "bar"
        anchors.fill: parent
        anchors.margins: Math.round(host.height * 0.12)
        spacing: Math.round(host.height * 0.12)

        ArtBox {
            Layout.preferredWidth: host.height * 0.72
            Layout.preferredHeight: host.height * 0.72
            cr: Math.max(6, host.height * 0.14)
        }
        ColumnLayout {
            Layout.fillWidth: true; spacing: 1
            Text {
                Layout.fillWidth: true; elide: Text.ElideRight
                text: host.trackTitle; color: host.fgColor
                font.family: host.fontName; font.pixelSize: Math.max(10, Math.round(host.height * 0.22))
                font.weight: host.hasUserFont ? Font.DemiBold : Font.Normal
                font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 600 })
            }
            Text {
                Layout.fillWidth: true; elide: Text.ElideRight
                text: host.trackArtist; color: host.secColor
                font.family: host.fontName; font.pixelSize: Math.max(9, Math.round(host.height * 0.17))
            }
        }
        Row {
            spacing: 4
            CtrlBtn { width: Math.round(host.height * 0.44); height: width; icon: Qt.resolvedUrl("../../../assets/icons/notch/skip-back.svg"); activeBtn: host.canPrev; onClicked: if (host.hasPlayer) MprisState.previous() }
            CtrlBtn { width: Math.round(host.height * 0.48); height: width; icon: Qt.resolvedUrl("../../../assets/icons/notch/" + (host.isPlaying ? "pause" : "play") + ".svg"); activeBtn: host.hasPlayer; onClicked: if (host.hasPlayer) MprisState.togglePlaying() }
            CtrlBtn { width: Math.round(host.height * 0.44); height: width; icon: Qt.resolvedUrl("../../../assets/icons/notch/skip-forward.svg"); activeBtn: host.canNext; onClicked: if (host.hasPlayer) MprisState.next() }
        }
    }

    // ── Square Layout ────────────────────────────────────────────
    Item {
        visible: host._layout === "square"
        anchors.fill: parent
        anchors.margins: Math.round(Math.min(host.width, host.height) * 0.08)

        readonly property real minS: Math.min(width, height)
        ArtBox {
            id: sqArt
            anchors.top: parent.top; anchors.left: parent.left
            width: parent.minS * 0.42; height: width
            cr: Math.max(8, width * 0.18)
        }
        CtrlBtn {
            anchors.top: parent.top; anchors.right: parent.right
            width: Math.max(22, parent.minS * 0.18); height: width
            icon: Qt.resolvedUrl("../../../assets/icons/notch/" + (host.isPlaying ? "pause" : "play") + ".svg")
            activeBtn: host.hasPlayer
            onClicked: if (host.hasPlayer) MprisState.togglePlaying()
        }
        Column {
            anchors { left: parent.left; right: parent.right; bottom: sqProg.top; bottomMargin: Math.max(6, parent.minS * 0.045) }
            spacing: 2
            Text {
                width: parent.width; elide: Text.ElideRight
                text: host.trackTitle; color: host.fgColor
                font.family: host.fontName; font.pixelSize: Math.max(10, Math.round(parent.parent.minS * 0.10))
                font.weight: host.hasUserFont ? Font.DemiBold : Font.Normal
                font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 600 })
            }
            Text {
                width: parent.width; elide: Text.ElideRight
                text: host.trackArtist; color: host.secColor
                font.family: host.fontName; font.pixelSize: Math.max(9, Math.round(parent.parent.minS * 0.08))
            }
        }
        Rectangle {
            id: sqProg
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
            height: 4; radius: 2; color: Qt.rgba(host.fgColor.r, host.fgColor.g, host.fgColor.b, 0.22)
            Rectangle { width: parent.width * host.progress; height: parent.height; radius: 2; color: host.fgColor }
        }
    }

    // ── Wide Layout ──────────────────────────────────────────────
    Item {
        id: wideBox
        visible: host._layout === "wide"
        anchors.fill: parent
        anchors.margins: Math.round(host.height * 0.10)

        ArtBox {
            id: wideArt
            visible: !host.lyricsActive
            anchors.left: parent.left; anchors.verticalCenter: parent.verticalCenter
            height: parent.height; width: height
            cr: Math.max(10, height * 0.16)
        }

        // Synced lyrics view in wide mode
        Item {
            visible: host.lyricsActive
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; right: parent.right }

            ColumnLayout {
                anchors.fill: parent; spacing: 4
                RowLayout {
                    Layout.fillWidth: true
                    Text {
                        visible: host.lyricsShowTitle
                        Layout.fillWidth: true; elide: Text.ElideRight
                        text: host.trackTitle + (host.trackArtist ? " — " + host.trackArtist : "")
                        color: host.secColor; font.family: host.fontName
                        font.pixelSize: Math.max(10, Math.round(host.height * 0.09))
                    }
                    Item { Layout.fillWidth: !host.lyricsShowTitle }
                    CtrlBtn {
                        Layout.preferredWidth: Math.max(20, host.height * 0.16); Layout.preferredHeight: Layout.preferredWidth
                        icon: Qt.resolvedUrl("../../../assets/icons/notch/file-text.svg")
                        activeBtn: true
                        onClicked: host.lyricsActive = false
                    }
                }
                LgSyncedLyricsView {
                    Layout.fillWidth: true; Layout.fillHeight: true
                    lines: typeof LyricsState !== "undefined" ? LyricsState.lines : []
                    synced: typeof LyricsState !== "undefined" && !!LyricsState.synced
                    status: typeof LyricsState !== "undefined" ? (LyricsState.status || "idle") : "missing"
                    currentPositionSec: host.trackPos
                    fontFamily: host.fontName
                    baseFontSize: Math.max(11, Math.round(host.height * 0.115))
                    blurEnabled: host.lyricsBlur
                    activeOpacity: host.lyricsActiveOp
                    inactiveOpacity: host.lyricsInactiveOp
                    textColor: host.fgColor
                    onSeekTo: (s) => { if (host.hasPlayer) MprisState.seek(s) }
                    onRetryLyrics: { if (typeof LyricsState !== "undefined" && LyricsState.fetch) LyricsState.fetch() }
                }
            }
        }

        ColumnLayout {
            visible: !host.lyricsActive
            anchors { left: wideArt.right; leftMargin: Math.round(host.height * 0.10); right: parent.right; top: parent.top; bottom: parent.bottom }
            spacing: Math.max(4, host.height * 0.03)

            RowLayout {
                Layout.fillWidth: true
                ColumnLayout {
                    Layout.fillWidth: true; spacing: 1
                    Text {
                        Layout.fillWidth: true; elide: Text.ElideRight
                        text: host.trackTitle; color: host.fgColor
                        font.family: host.fontName; font.pixelSize: Math.max(11, Math.round(host.height * 0.13))
                        font.weight: host.hasUserFont ? Font.DemiBold : Font.Normal
                        font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 600 })
                    }
                    Text {
                        Layout.fillWidth: true; elide: Text.ElideRight
                        text: host.trackArtist; color: host.secColor
                        font.family: host.fontName; font.pixelSize: Math.max(10, Math.round(host.height * 0.10))
                    }
                }
                CtrlBtn {
                    Layout.preferredWidth: Math.max(20, host.height * 0.18); Layout.preferredHeight: Layout.preferredWidth
                    icon: Qt.resolvedUrl("../../../assets/icons/notch/file-text.svg")
                    activeBtn: host.hasPlayer
                    opacity: host.lyricsActive ? 1.0 : 0.55
                    onClicked: host.lyricsActive = !host.lyricsActive
                }
            }

            // Interactive scrub bar
            Item {
                Layout.fillWidth: true; Layout.preferredHeight: 16
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2
                    color: Qt.rgba(host.fgColor.r, host.fgColor.g, host.fgColor.b, 0.22)
                    Rectangle { width: parent.width * host.progress; height: parent.height; radius: 2; color: host.fgColor }
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    enabled: host.hasPlayer && host.trackLen > 0
                    onClicked: (m) => MprisState.seek(Math.max(0, Math.min(1, m.x / width)) * host.trackLen)
                }
            }

            RowLayout {
                Layout.fillWidth: true
                Text { text: host.fmtSec(host.trackPos); color: host.secColor; font.family: host.fontName; font.pixelSize: Math.max(8, Math.round(host.height * 0.08)); font.features: ({ "tnum": 1 }) }
                Item { Layout.fillWidth: true }
                Row {
                    spacing: Math.max(8, host.height * 0.08)
                    CtrlBtn { width: Math.max(20, host.height * 0.20); height: width; icon: Qt.resolvedUrl("../../../assets/icons/notch/skip-back.svg"); activeBtn: host.canPrev; onClicked: if (host.hasPlayer) MprisState.previous() }
                    CtrlBtn { width: Math.max(24, host.height * 0.24); height: width; icon: Qt.resolvedUrl("../../../assets/icons/notch/" + (host.isPlaying ? "pause" : "play") + ".svg"); activeBtn: host.hasPlayer; onClicked: if (host.hasPlayer) MprisState.togglePlaying() }
                    CtrlBtn { width: Math.max(20, host.height * 0.20); height: width; icon: Qt.resolvedUrl("../../../assets/icons/notch/skip-forward.svg"); activeBtn: host.canNext; onClicked: if (host.hasPlayer) MprisState.next() }
                }
                Item { Layout.fillWidth: true }
                Text { text: host.fmtSec(host.trackLen); color: host.secColor; font.family: host.fontName; font.pixelSize: Math.max(8, Math.round(host.height * 0.08)); font.features: ({ "tnum": 1 }) }
            }
        }
    }

    // ── Tall / Portrait Layout ───────────────────────────────────
    ColumnLayout {
        visible: host._layout === "tallwide"
        anchors.fill: parent
        anchors.margins: Math.round(Math.min(host.width, host.height) * 0.08)
        spacing: Math.max(6, host.width * 0.04)

        ArtBox {
            visible: !host.lyricsActive
            Layout.fillWidth: true
            Layout.preferredHeight: width
            cr: Math.max(12, width * 0.08)
        }
        LgSyncedLyricsView {
            visible: host.lyricsActive
            Layout.fillWidth: true
            Layout.fillHeight: true
            lines: typeof LyricsState !== "undefined" ? LyricsState.lines : []
            synced: typeof LyricsState !== "undefined" && !!LyricsState.synced
            status: typeof LyricsState !== "undefined" ? (LyricsState.status || "idle") : "missing"
            currentPositionSec: host.trackPos
            fontFamily: host.fontName
            baseFontSize: Math.max(12, Math.round(host.width * 0.075))
            blurEnabled: host.lyricsBlur
            activeOpacity: host.lyricsActiveOp
            inactiveOpacity: host.lyricsInactiveOp
            textColor: host.fgColor
            onSeekTo: (s) => { if (host.hasPlayer) MprisState.seek(s) }
            onRetryLyrics: { if (typeof LyricsState !== "undefined" && LyricsState.fetch) LyricsState.fetch() }
        }
        RowLayout {
            Layout.fillWidth: true
            ColumnLayout {
                Layout.fillWidth: true; spacing: 1
                Text {
                    visible: !host.lyricsActive || host.lyricsShowTitle
                    Layout.fillWidth: true; elide: Text.ElideRight; horizontalAlignment: Text.AlignLeft
                    text: host.trackTitle; color: host.fgColor
                    font.family: host.fontName; font.pixelSize: Math.max(12, Math.round(host.width * 0.075))
                    font.weight: host.hasUserFont ? Font.DemiBold : Font.Normal
                    font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 600 })
                }
                Text {
                    visible: !host.lyricsActive || host.lyricsShowTitle
                    Layout.fillWidth: true; elide: Text.ElideRight; horizontalAlignment: Text.AlignLeft
                    text: host.trackArtist; color: host.secColor
                    font.family: host.fontName; font.pixelSize: Math.max(10, Math.round(host.width * 0.058))
                }
            }
            CtrlBtn {
                Layout.preferredWidth: Math.max(22, host.width * 0.12); Layout.preferredHeight: Layout.preferredWidth
                icon: Qt.resolvedUrl("../../../assets/icons/notch/file-text.svg")
                activeBtn: host.hasPlayer
                opacity: host.lyricsActive ? 1.0 : 0.55
                onClicked: host.lyricsActive = !host.lyricsActive
            }
        }
        Item {
            Layout.fillWidth: true; Layout.preferredHeight: 14
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter; width: parent.width; height: 4; radius: 2
                color: Qt.rgba(host.fgColor.r, host.fgColor.g, host.fgColor.b, 0.22)
                Rectangle { width: parent.width * host.progress; height: parent.height; radius: 2; color: host.fgColor }
            }
        }
        Row {
            Layout.alignment: Qt.AlignHCenter; spacing: Math.max(14, host.width * 0.08)
            CtrlBtn { width: Math.max(24, host.width * 0.14); height: width; icon: Qt.resolvedUrl("../../../assets/icons/notch/skip-back.svg"); activeBtn: host.canPrev; onClicked: if (host.hasPlayer) MprisState.previous() }
            CtrlBtn { width: Math.max(28, host.width * 0.18); height: width; icon: Qt.resolvedUrl("../../../assets/icons/notch/" + (host.isPlaying ? "pause" : "play") + ".svg"); activeBtn: host.hasPlayer; onClicked: if (host.hasPlayer) MprisState.togglePlaying() }
            CtrlBtn { width: Math.max(24, host.width * 0.14); height: width; icon: Qt.resolvedUrl("../../../assets/icons/notch/skip-forward.svg"); activeBtn: host.canNext; onClicked: if (host.hasPlayer) MprisState.next() }
        }
    }
}
