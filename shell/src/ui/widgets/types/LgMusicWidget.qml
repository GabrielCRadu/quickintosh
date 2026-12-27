// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/music/contents/ui/main.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// Adapted for Quickshell / Quickintosh using MprisState, LyricsState, AlbumSamples,
// existing notch SVG icons (no Apple assets), and bundled SIL OFL DM Sans.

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
        : (host.isLight ? "#ffffff" : "#1A1B1E")
    readonly property color solidBgBot: _hasTint
        ? Qt.hsla(Math.max(0, _rawSample.hslHue), Math.max(_rawSample.hslSaturation, 0.25), 0.06 + _rawSample.hslLightness * 0.20, 1.0)
        : (host.isLight ? "#ffffff" : "#1A1B1E")
    readonly property color accentColor: _hasTint
        ? Qt.hsla(Math.max(0, _rawSample.hslHue), Math.max(_rawSample.hslSaturation, 0.55), Math.max(_rawSample.hslLightness, 0.75), 1.0)
        : host.fgColor
    readonly property color lyricsAccentColor: _hasTint ? host._sampledTint : Qt.rgba(1, 1, 1, 0.35)
    readonly property color glassTint: host.isGlass && host._hasTint
        ? host._sampledTint
        : ((host.isGlass && host.isLight) ? "#ffffff" : "#000000")
    readonly property bool _darkScrim: host.lyricsActive && host._layout === "tallwide"
    readonly property color fgColor: (host.isLight && !host._hasTint && !host._darkScrim) ? "#1A1B1E" : "#ffffff"
    readonly property color secColor: (host.isLight && !host._hasTint && !host._darkScrim) ? Qt.rgba(0.102, 0.106, 0.118, 0.55) : Qt.rgba(1, 1, 1, 0.55)

    readonly property bool lyricsBlur: host.widgetData?.lgLyricsBlur !== false
    readonly property bool lyricsShowTitle: host.widgetData?.lgLyricsShowTitle !== false
    readonly property real lyricsActiveOp: (host.widgetData?.lgLyricsActiveOpacity ?? 100) / 100
    readonly property real lyricsInactiveOp: (host.widgetData?.lgLyricsInactiveOpacity ?? 40) / 100
    readonly property bool _desktopPaused: host.desktopWidget
        && typeof RenderingState !== "undefined"
        && (!!RenderingState.desktopHidden || !!RenderingState.covered)
    readonly property bool reduceMotion: SettingsPreferences.accessibility.reduceMotion || host._desktopPaused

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
    readonly property string trackArtist: hasPlayer ? (MprisState.trackArtist || "—") : I18n.tr("Play something to see it here")
    readonly property string artUrl: hasPlayer ? (MprisState.artUrl || "") : ""
    readonly property real trackPos: hasPlayer ? MprisState.position : 0
    readonly property real trackLen: hasPlayer ? MprisState.length : 0
    readonly property real progress: trackLen > 0 ? Math.max(0, Math.min(1, trackPos / trackLen)) : 0
    readonly property bool canPrev: hasPlayer && MprisState.canGoPrevious
    readonly property bool canNext: hasPlayer && MprisState.canGoNext

    property bool lyricsActive: false
    property bool _lyricsAnimating: false
    property bool _watchingPos: false
    property bool _watchingLyrics: false
    function _syncWatchers() {
        const wantPos = host.visible && !host._desktopPaused && !host.isSnapshot
        if (wantPos !== host._watchingPos) {
            host._watchingPos = wantPos
            if (typeof MprisState !== "undefined" && MprisState.watchPosition) MprisState.watchPosition(wantPos)
        }
        const wantLyr = wantPos && host.lyricsActive
        if (wantLyr !== host._watchingLyrics) {
            host._watchingLyrics = wantLyr
            if (typeof LyricsState !== "undefined" && LyricsState.watch) LyricsState.watch(wantLyr)
        }
    }
    onLyricsActiveChanged: {
        host._lyricsAnimating = true
        lyricsAnimReset.restart()
        host._syncWatchers()
    }
    on_DesktopPausedChanged: host._syncWatchers()
    Timer { id: lyricsAnimReset; interval: 250; onTriggered: host._lyricsAnimating = false }

    Component.onCompleted: {
        host._syncWatchers()
        host._syncArtProbe()
    }
    Component.onDestruction: {
        if (host._watchingPos && typeof MprisState !== "undefined" && MprisState.watchPosition) MprisState.watchPosition(false)
        if (host._watchingLyrics && typeof LyricsState !== "undefined" && LyricsState.watch) LyricsState.watch(false)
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
        : _ar >= 1.6 ? "wide"
        : (_ar <= 0.85 && host.height >= host.width * 1.55) ? "tallwide"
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
        color: Qt.rgba(host.fgColor.r, host.fgColor.g, host.fgColor.b, 0.10)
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
            sourceSize: Qt.size(Math.max(16, Math.ceil(Math.max(width, height) * 2)), Math.max(16, Math.ceil(Math.max(width, height) * 2)))
            layer.enabled: host.artUrl !== ""
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: artMask
            }
        }
        Rectangle { id: artMask; anchors.fill: parent; radius: parent.cr; visible: false; layer.enabled: host.artUrl !== "" }
    }

    // Matches reference ControlButton.qml press/release scale bounce (100ms InQuad -> 300ms OutBack overshoot 2.5)
    component CtrlBtn: Item {
        id: cb
        property url icon: ""
        property bool activeBtn: true
        property real iconSize: 20
        property real iconScale: 1.0
        signal clicked()
        implicitWidth: iconSize * 1.4
        implicitHeight: iconSize * 1.6
        opacity: activeBtn ? (ma.containsMouse ? 0.88 : 1.0) : 0.30
        Behavior on opacity { NumberAnimation { duration: 120 } }

        TintedSvg {
            anchors.centerIn: parent
            width: cb.iconSize; height: cb.iconSize
            source: cb.icon; color: host.fgColor
            scale: cb.iconScale
        }
        SequentialAnimation {
            id: bounceAnim
            NumberAnimation { target: cb; property: "iconScale"; to: 0.7; duration: host.reduceMotion ? 0 : 100; easing.type: Easing.InQuad }
            NumberAnimation { target: cb; property: "iconScale"; to: 1.0; duration: host.reduceMotion ? 0 : 300; easing.type: Easing.OutBack; easing.overshoot: 2.5 }
        }
        MouseArea {
            id: ma; anchors.fill: parent; hoverEnabled: true; enabled: cb.activeBtn
            cursorShape: Qt.PointingHandCursor
            onClicked: { bounceAnim.restart(); cb.clicked() }
        }
    }

    // Matches reference MusicSlider.qml (hover track height 150ms OutCubic, fill width 200ms)
    component ScrubBar: Item {
        id: sb
        property real fontSize: 10
        implicitHeight: barHit.height + 2 + timeRow.implicitHeight
        function _seekTo(mx) {
            if (host.hasPlayer && host.trackLen > 0)
                MprisState.seek(Math.max(0, Math.min(1, mx / Math.max(1, barHit.width))) * host.trackLen)
        }
        Item {
            id: barHit
            anchors { top: parent.top; left: parent.left; right: parent.right }
            height: 12
            Rectangle {
                id: track
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                height: sbMouse.containsMouse || sbMouse.pressed ? 6 : 4
                radius: height / 2
                color: Qt.rgba(host.fgColor.r, host.fgColor.g, host.fgColor.b, 0.20)
                Behavior on height { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                Rectangle {
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width: parent.width * host.progress
                    radius: parent.radius
                    color: host.accentColor
                    Behavior on width { NumberAnimation { duration: 200 } }
                }
            }
            MouseArea {
                id: sbMouse; anchors.fill: parent; hoverEnabled: true
                enabled: host.hasPlayer && host.trackLen > 0
                cursorShape: Qt.PointingHandCursor
                onPressed: function(mouse) { sb._seekTo(mouse.x) }
                onPositionChanged: function(mouse) { if (pressed) sb._seekTo(mouse.x) }
            }
        }
        Item {
            id: timeRow
            anchors { top: barHit.bottom; topMargin: 2; left: parent.left; right: parent.right }
            implicitHeight: Math.max(10, sb.fontSize * 1.2)
            Text {
                anchors.left: parent.left
                text: host.fmtSec(host.trackPos)
                color: host.fgColor; opacity: 0.55
                font.family: host.fontName; font.pixelSize: sb.fontSize
                font.features: ({ "tnum": 1 })
            }
            Text {
                anchors.right: parent.right
                text: host.fmtSec(host.trackLen)
                color: host.fgColor; opacity: 0.55
                font.family: host.fontName; font.pixelSize: sb.fontSize
                font.features: ({ "tnum": 1 })
            }
        }
    }

    component LyricsPill: Rectangle {
        id: lp
        property real s: 190
        property real pillHeight: Math.round(s * 0.09)
        property real fontPx: Math.max(8, Math.round(s * 0.05))
        property real iconPx: Math.round(s * 0.068)
        property real padH: Math.round(s * 0.08)
        width: lpRow.width + padH
        height: pillHeight
        radius: height / 2
        color: host.lyricsActive ? host.lyricsAccentColor : Qt.rgba(1, 1, 1, 0.30)
        Behavior on color { ColorAnimation { duration: 280 } }
        Row {
            id: lpRow; anchors.centerIn: parent; spacing: Math.round(lp.s * 0.025)
            TintedSvg {
                anchors.verticalCenter: parent.verticalCenter
                width: lp.iconPx; height: lp.iconPx
                source: Qt.resolvedUrl("../../../assets/icons/notch/file-text.svg")
                color: "#ffffff"
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: I18n.tr("Lyrics"); color: "#ffffff"
                font.family: host.fontName; font.pixelSize: lp.fontPx
                font.weight: host.hasUserFont ? Font.Medium : Font.Normal
                font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 500 })
            }
        }
        MouseArea {
            anchors.fill: parent; cursorShape: Qt.PointingHandCursor
            onClicked: host.lyricsActive = !host.lyricsActive
        }
    }

    // ── Bar Layout (matches reference BarLayout.qml) ─────────────
    Item {
        visible: host._layout === "bar"
        anchors.fill: parent
        readonly property real h: height
        readonly property real pad: Math.round(h * 0.12)

        ArtBox {
            id: barArt
            anchors { left: parent.left; top: parent.top; bottom: parent.bottom; margins: parent.pad }
            width: height
            cr: Math.round(height * 0.12)
        }

        Item {
            anchors {
                left: barArt.right; leftMargin: parent.pad
                top: parent.top; bottom: parent.bottom
                right: barControls.left; rightMargin: Math.round(parent.pad * 0.5)
                topMargin: parent.pad; bottomMargin: parent.pad
            }
            Column {
                anchors { left: parent.left; right: parent.right; top: parent.top }
                spacing: 1
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: host.trackTitle; color: host.fgColor
                    font.family: host.fontName
                    font.pixelSize: Math.max(8, Math.round(parent.parent.parent.h * 0.19))
                    font.weight: host.hasUserFont ? Font.DemiBold : Font.Normal
                    font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 600 })
                }
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: host.trackArtist; color: host.secColor
                    font.family: host.fontName
                    font.pixelSize: Math.max(6, Math.round(parent.parent.parent.h * 0.14))
                    font.weight: host.hasUserFont ? Font.Medium : Font.Normal
                    font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 500 })
                }
            }
            Rectangle {
                anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                height: 3; radius: 1.5
                color: Qt.rgba(host.fgColor.r, host.fgColor.g, host.fgColor.b, 0.15)
                Rectangle {
                    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
                    width: parent.width * host.progress
                    radius: parent.radius; color: host.accentColor; opacity: 0.85
                    Behavior on width { NumberAnimation { duration: 200 } }
                }
            }
        }

        Row {
            id: barControls
            anchors { right: parent.right; rightMargin: parent.pad; verticalCenter: parent.verticalCenter }
            spacing: Math.round(parent.h * 0.08)
            readonly property real ico: Math.max(14, Math.round(parent.h * 0.28))
            CtrlBtn { iconSize: barControls.ico; icon: Qt.resolvedUrl("../../../assets/icons/notch/skip-back.svg"); activeBtn: host.canPrev; onClicked: if (host.hasPlayer) MprisState.previous() }
            CtrlBtn { iconSize: barControls.ico; icon: Qt.resolvedUrl("../../../assets/icons/notch/" + (host.isPlaying ? "pause" : "play") + ".svg"); activeBtn: host.hasPlayer; onClicked: if (host.hasPlayer) MprisState.togglePlaying() }
            CtrlBtn { iconSize: barControls.ico; icon: Qt.resolvedUrl("../../../assets/icons/notch/skip-forward.svg"); activeBtn: host.canNext; onClicked: if (host.hasPlayer) MprisState.next() }
        }
    }

    // ── Square Layout (matches reference SquareLayout.qml) ───────
    Item {
        visible: host._layout === "square"
        anchors.fill: parent
        readonly property real s: Math.min(width, height)
        readonly property real m: Math.round(s * 0.08)

        // Full-bleed squircle-masked album art background with bottom dark scrim
        Item {
            id: sqBgSrc
            anchors.fill: parent; visible: false; layer.enabled: host._layout === "square" && host.artUrl !== ""
            Image {
                anchors.fill: parent; source: host.artUrl; fillMode: Image.PreserveAspectCrop; smooth: true; asynchronous: true
                sourceSize: Qt.size(Math.max(16, Math.ceil(Math.max(width, height) * 2)), Math.max(16, Math.ceil(Math.max(width, height) * 2)))
            }
            Rectangle {
                anchors.fill: parent
                gradient: Gradient {
                    GradientStop { position: 0.0;  color: Qt.rgba(0, 0, 0, 0.35) }
                    GradientStop { position: 0.35; color: Qt.rgba(0, 0, 0, 0.45) }
                    GradientStop { position: 0.85; color: Qt.rgba(0, 0, 0, 0.90) }
                    GradientStop { position: 1.0;  color: Qt.rgba(0, 0, 0, 0.97) }
                }
            }
        }
        LgSquircleMask { id: sqMask; anchors.fill: parent; cornerRadius: glass.radius; roundness: glass.roundness }
        MultiEffect { anchors.fill: parent; source: sqBgSrc; maskEnabled: true; maskSource: sqMask; visible: host.artUrl !== "" }

        // Fallback centered art square when no album art
        Rectangle {
            visible: host.artUrl === ""
            anchors.centerIn: parent
            width: parent.s * 0.30; height: width; radius: width * 0.15
            color: Qt.rgba(host.fgColor.r, host.fgColor.g, host.fgColor.b, 0.08)
            TintedSvg {
                anchors.centerIn: parent; width: parent.width * 0.50; height: width
                source: Qt.resolvedUrl("../../../assets/icons/notch/music.svg")
                color: host.secColor
            }
        }

        Item {
            anchors.fill: parent; anchors.margins: parent.m
            Column {
                anchors { left: parent.left; right: parent.right; bottom: sqControls.top; bottomMargin: Math.round(parent.parent.s * 0.04) }
                spacing: 2
                Text {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                    text: host.trackTitle; color: host.fgColor
                    font.family: host.fontName; font.pixelSize: Math.max(12, Math.round(parent.parent.parent.s * 0.068))
                    font.weight: host.hasUserFont ? Font.DemiBold : Font.Normal
                    font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 600 })
                }
                Text {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                    text: host.trackArtist; color: host.secColor
                    font.family: host.fontName; font.pixelSize: Math.max(9, Math.round(parent.parent.parent.s * 0.049))
                }
            }
            Row {
                id: sqControls
                anchors { bottom: parent.bottom; horizontalCenter: parent.horizontalCenter }
                spacing: Math.round(parent.parent.s * 0.08)
                readonly property real ico: Math.max(20, Math.round(parent.parent.s * 0.11))
                CtrlBtn { iconSize: sqControls.ico; icon: Qt.resolvedUrl("../../../assets/icons/notch/skip-back.svg"); activeBtn: host.canPrev; onClicked: if (host.hasPlayer) MprisState.previous() }
                CtrlBtn { iconSize: sqControls.ico; icon: Qt.resolvedUrl("../../../assets/icons/notch/" + (host.isPlaying ? "pause" : "play") + ".svg"); activeBtn: host.hasPlayer; onClicked: if (host.hasPlayer) MprisState.togglePlaying() }
                CtrlBtn { iconSize: sqControls.ico; icon: Qt.resolvedUrl("../../../assets/icons/notch/skip-forward.svg"); activeBtn: host.canNext; onClicked: if (host.hasPlayer) MprisState.next() }
            }
        }
    }

    // ── Wide Layout (matches reference WideLayout.qml) ───────────
    Item {
        id: wideBox
        visible: host._layout === "wide"
        anchors.fill: parent
        readonly property real s: height
        readonly property real m: Math.round(s * 0.08)

        // Normal content (cross-fades out 280ms OutQuart when lyrics active)
        Item {
            anchors.fill: parent
            opacity: host.lyricsActive ? 0 : 1
            visible: opacity > 0
            Behavior on opacity { NumberAnimation { duration: host.reduceMotion ? 0 : 280; easing.type: Easing.OutQuart } }

            Item {
                anchors.fill: parent; anchors.margins: wideBox.m

                ScrubBar {
                    id: wideSlider
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    fontSize: Math.max(9, Math.round(wideBox.s * 0.048))
                }

                Item {
                    anchors { top: parent.top; left: parent.left; right: parent.right; bottom: wideSlider.top; bottomMargin: Math.round(wideBox.s * 0.03) }

                    ArtBox {
                        id: wideArt
                        anchors { top: parent.top; left: parent.left; bottom: parent.bottom }
                        width: height; cr: Math.round(height * 0.08)
                    }

                    Item {
                        anchors { top: parent.top; left: wideArt.right; leftMargin: wideBox.m; right: parent.right; bottom: parent.bottom }
                        Column {
                            anchors.centerIn: parent; width: parent.width
                            spacing: Math.round(wideBox.s * 0.03)
                            Column {
                                width: parent.width; spacing: 2
                                Text {
                                    width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                                    text: host.trackTitle; color: host.fgColor
                                    font.family: host.fontName; font.pixelSize: Math.max(11, Math.round(wideBox.s * 0.082))
                                    font.weight: host.hasUserFont ? Font.DemiBold : Font.Normal
                                    font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 600 })
                                }
                                Text {
                                    width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                                    text: host.trackArtist; color: host.secColor
                                    font.family: host.fontName; font.pixelSize: Math.max(9, Math.round(wideBox.s * 0.060))
                                }
                            }
                            Row {
                                anchors.horizontalCenter: parent.horizontalCenter
                                spacing: Math.round(wideBox.s * 0.06)
                                readonly property real ico: Math.max(20, Math.round(wideBox.s * 0.136))
                                CtrlBtn { iconSize: parent.ico; icon: Qt.resolvedUrl("../../../assets/icons/notch/skip-back.svg"); activeBtn: host.canPrev; onClicked: if (host.hasPlayer) MprisState.previous() }
                                CtrlBtn { iconSize: parent.ico; icon: Qt.resolvedUrl("../../../assets/icons/notch/" + (host.isPlaying ? "pause" : "play") + ".svg"); activeBtn: host.hasPlayer; onClicked: if (host.hasPlayer) MprisState.togglePlaying() }
                                CtrlBtn { iconSize: parent.ico; icon: Qt.resolvedUrl("../../../assets/icons/notch/skip-forward.svg"); activeBtn: host.canNext; onClicked: if (host.hasPlayer) MprisState.next() }
                            }
                        }
                    }
                }
            }
        }

        // Synced lyrics view (280ms OutQuart fade + scale 0.96 -> 1.0)
        Item {
            anchors.fill: parent
            opacity: host.lyricsActive ? 1 : 0
            scale: host.lyricsActive ? 1 : 0.96
            visible: opacity > 0
            transformOrigin: Item.Center
            Behavior on opacity { NumberAnimation { duration: host.reduceMotion ? 0 : 280; easing.type: Easing.OutQuart } }
            Behavior on scale   { NumberAnimation { duration: host.reduceMotion ? 0 : 280; easing.type: Easing.OutQuart } }

            Text {
                id: wideLyricsTitle
                anchors { top: parent.top; topMargin: wideLyricsBtn.height + wideBox.m; left: parent.left; right: parent.right }
                horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                visible: host.lyricsActive && host.lyricsShowTitle && host.trackTitle !== ""
                text: host.trackTitle; color: host.fgColor
                font.family: host.fontName; font.pixelSize: Math.max(11, Math.round(wideBox.s * 0.06))
                font.weight: host.hasUserFont ? Font.DemiBold : Font.Normal
                font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 600 })
            }
            LgSyncedLyricsView {
                anchors {
                    fill: parent
                    topMargin: (wideLyricsTitle.visible ? wideLyricsTitle.implicitHeight + Math.round(wideBox.s * 0.02) : 0) + wideLyricsBtn.height + wideBox.m
                    leftMargin: wideBox.m; rightMargin: wideBox.m; bottomMargin: wideBox.m
                }
                lines: typeof LyricsState !== "undefined" ? LyricsState.lines : []
                synced: typeof LyricsState !== "undefined" && !!LyricsState.synced
                status: typeof LyricsState !== "undefined" ? (LyricsState.status || "idle") : "missing"
                currentPositionSec: host.trackPos
                fontFamily: host.fontName
                baseFontSize: Math.max(12, Math.round(wideBox.s * 0.115))
                blurEnabled: host.lyricsBlur
                activeOpacity: host.lyricsActiveOp
                inactiveOpacity: host.lyricsInactiveOp
                textColor: host.fgColor
                onSeekTo: (sec) => { if (host.hasPlayer) MprisState.seek(sec) }
                onRetryLyrics: { if (typeof LyricsState !== "undefined" && LyricsState.fetch) LyricsState.fetch() }
            }
        }

        // Single persistent top-right Lyrics pill
        LyricsPill {
            id: wideLyricsBtn
            anchors { top: parent.top; right: parent.right; topMargin: wideBox.m; rightMargin: wideBox.m }
            s: wideBox.s
        }
    }

    // ── Tall / Portrait Layout (matches reference TallWideLayout.qml) ─
    Item {
        id: tallBox
        visible: host._layout === "tallwide"
        anchors.fill: parent
        readonly property real s: width
        readonly property real m: Math.round(s * 0.08)
        readonly property real btnH: Math.round(s * 0.078)

        Item {
            anchors.fill: parent; anchors.margins: tallBox.m

            Item {
                anchors.fill: parent
                opacity: host.lyricsActive ? 0 : 1
                visible: opacity > 0
                Behavior on opacity { NumberAnimation { duration: host.reduceMotion ? 0 : (host.lyricsActive ? 250 : 450); easing.type: Easing.OutQuart } }

                ArtBox {
                    id: tallArt
                    anchors { top: parent.top; left: parent.left; right: parent.right }
                    height: width; cr: Math.round(width * 0.08)
                }
                Column {
                    anchors { top: tallArt.bottom; topMargin: Math.round(tallBox.s * 0.03); left: parent.left; right: parent.right }
                    spacing: 2
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: host.trackTitle; color: host.fgColor
                        font.family: host.fontName; font.pixelSize: Math.max(11, Math.round(tallBox.s * 0.068))
                        font.weight: host.hasUserFont ? Font.DemiBold : Font.Normal
                        font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 600 })
                    }
                    Text {
                        width: parent.width; elide: Text.ElideRight
                        text: host.trackArtist; color: host.secColor
                        font.family: host.fontName; font.pixelSize: Math.max(9, Math.round(tallBox.s * 0.052))
                    }
                }
                ScrubBar {
                    id: tallSlider
                    anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
                    fontSize: Math.max(8, Math.round(tallBox.s * 0.040))
                }
            }

            // Lyrics view (280ms OutQuart fade + scale)
            Item {
                anchors { top: parent.top; topMargin: tallBox.m; left: parent.left; right: parent.right; bottom: tallLyricsBtn.top; bottomMargin: Math.round(tallBox.s * 0.04) }
                opacity: host.lyricsActive ? 1 : 0
                scale: host.lyricsActive ? 1 : 0.96
                visible: opacity > 0
                transformOrigin: Item.Center
                Behavior on opacity { NumberAnimation { duration: host.reduceMotion ? 0 : 280; easing.type: Easing.OutQuart } }
                Behavior on scale   { NumberAnimation { duration: host.reduceMotion ? 0 : 280; easing.type: Easing.OutQuart } }

                Text {
                    id: tallLyricsTitle
                    anchors { top: parent.top; left: parent.left; right: parent.right }
                    horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                    visible: host.lyricsActive && host.lyricsShowTitle && host.trackTitle !== ""
                    text: host.trackTitle; color: host.fgColor
                    font.family: host.fontName; font.pixelSize: Math.max(11, Math.round(tallBox.s * 0.056))
                    font.weight: host.hasUserFont ? Font.DemiBold : Font.Normal
                    font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 600 })
                }
                LgSyncedLyricsView {
                    anchors { fill: parent; topMargin: tallLyricsTitle.visible ? tallLyricsTitle.implicitHeight + Math.round(tallBox.s * 0.02) : 0 }
                    lines: typeof LyricsState !== "undefined" ? LyricsState.lines : []
                    synced: typeof LyricsState !== "undefined" && !!LyricsState.synced
                    status: typeof LyricsState !== "undefined" ? (LyricsState.status || "idle") : "missing"
                    currentPositionSec: host.trackPos
                    fontFamily: host.fontName
                    baseFontSize: Math.max(11, Math.round(tallBox.s * 0.070))
                    blurEnabled: host.lyricsBlur
                    activeOpacity: host.lyricsActiveOp
                    inactiveOpacity: host.lyricsInactiveOp
                    textColor: host.fgColor
                    onSeekTo: (sec) => { if (host.hasPlayer) MprisState.seek(sec) }
                    onRetryLyrics: { if (typeof LyricsState !== "undefined" && LyricsState.fetch) LyricsState.fetch() }
                }
            }

            // Floating Lyrics pill (slides smoothly 180ms InOutQuart)
            LyricsPill {
                id: tallLyricsBtn
                anchors.right: parent.right
                s: tallBox.s; pillHeight: tallBox.btnH
                fontPx: Math.max(7, Math.round(tallBox.s * 0.042))
                iconPx: Math.round(tallBox.s * 0.052)
                readonly property real normalY: tallArt.height + Math.round(tallBox.s * 0.03) + Math.round(tallBox.s * 0.08) + Math.round(tallBox.s * 0.055) + 12
                y: host.lyricsActive ? (tallBox.height - tallBox.m - tallControls.height - Math.round(tallBox.s * 0.04) - tallBox.btnH - tallBox.m) : normalY
                Behavior on y { enabled: host._lyricsAnimating && !host.reduceMotion; NumberAnimation { duration: 180; easing.type: Easing.InOutQuart } }
            }
        }

        // Controls row (slides smoothly 180ms InOutQuart)
        Row {
            id: tallControls
            anchors.horizontalCenter: parent.horizontalCenter
            readonly property real normalY: tallBox.height - tallBox.m - tallSlider.implicitHeight - Math.round(tallBox.s * 0.03) - height
            y: host.lyricsActive ? (tallBox.height - tallBox.m - height) : normalY
            Behavior on y { enabled: host._lyricsAnimating && !host.reduceMotion; NumberAnimation { duration: 180; easing.type: Easing.InOutQuart } }
            spacing: Math.round(tallBox.s * 0.08)
            readonly property real ico: Math.max(16, Math.round(tallBox.s * 0.105))
            CtrlBtn { iconSize: tallControls.ico; icon: Qt.resolvedUrl("../../../assets/icons/notch/skip-back.svg"); activeBtn: host.canPrev; onClicked: if (host.hasPlayer) MprisState.previous() }
            CtrlBtn { iconSize: tallControls.ico; icon: Qt.resolvedUrl("../../../assets/icons/notch/" + (host.isPlaying ? "pause" : "play") + ".svg"); activeBtn: host.hasPlayer; onClicked: if (host.hasPlayer) MprisState.togglePlaying() }
            CtrlBtn { iconSize: tallControls.ico; icon: Qt.resolvedUrl("../../../assets/icons/notch/skip-forward.svg"); activeBtn: host.canNext; onClicked: if (host.hasPlayer) MprisState.next() }
        }
    }
}
