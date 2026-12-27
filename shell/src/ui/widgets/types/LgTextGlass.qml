// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (1-common/components/TextGlass.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// Adapted for Quickshell / Quickintosh using WidgetState.desktopBackdrop.glyphSource
// (same-window safe) with approved lg_* defaults and fallback on missing backdrop / shader error.

import QtQuick
import Quickshell
import qs.services
import "lgSharedBlur.js" as SharedBlur

Item {
    id: glass

    property var widgetConfig: null
    property Item maskSource: null

    property real refractThickness: widgetConfig?.lgRefractThickness ?? 22
    property real refractIOR: widgetConfig?.lgRefractIOR ?? 1.70
    property real refractScale: widgetConfig?.lgRefractScale ?? 60
    property color tint: "#ffffff"
    property real tintAlpha: 0
    property real chromaStrength: (widgetConfig?.lgChromaStrength ?? 30) / 100
    property real blurRadius: widgetConfig?.lgBlurRadius ?? 2
    property int blurAlgorithm: widgetConfig?.lgBlurAlgorithm ?? 0
    property bool specEnabled: true
    property real specStrength: (widgetConfig?.lgSpecStrength ?? 85) / 100
    property bool realtimeRefraction: !!(widgetConfig?.lgRealtimeRefraction)
    property real fallbackOpacity: 0.55
    property bool solidMode: false
    property color solidColor: "#1A1B1E"

    property Item backdropSource: null
    property Item backdropRoot: null
    property bool mirrorBackdropY: true
    property bool desktopWidget: false
    property string shaderDir: Quickshell.shellDir + "/assets/shaders/lg-glass/"
    readonly property string _resolvedShaderDir: glass.shaderDir.length > 0
        ? glass.shaderDir : (Quickshell.shellDir + "/assets/shaders/lg-glass/")

    readonly property real _sdfRange: 64.0
    readonly property real _sdfBlurPx: Math.max(5.0, glass.refractThickness * 0.8)

    readonly property var _sharedBackdrop: (typeof WidgetState !== "undefined" && WidgetState.desktopBackdrop)
        ? WidgetState.desktopBackdrop : null
    readonly property bool _sameWindow: _sharedBackdrop !== null && _sharedBackdrop.win === QsWindow.window
    readonly property Item wallpaperItem: {
        if (glass.backdropSource !== null) return glass.backdropSource
        if (_sharedBackdrop && _sharedBackdrop.glyphSource && _sameWindow) return _sharedBackdrop.glyphSource
        return null
    }
    readonly property Item coordRoot: {
        if (glass.backdropRoot !== null) return glass.backdropRoot
        if (glass.backdropSource !== null) return glass.backdropSource
        if (_sharedBackdrop && _sharedBackdrop.win) return _sharedBackdrop.win.contentItem
        return null
    }
    readonly property real _sourceW: {
        if (glass.backdropSource !== null) return glass.backdropSource.width
        if (_sharedBackdrop && _sharedBackdrop.screenSize) return _sharedBackdrop.screenSize.width
        return wallpaperItem ? wallpaperItem.width : 0
    }
    readonly property real _sourceH: {
        if (glass.backdropSource !== null) return glass.backdropSource.height
        if (_sharedBackdrop && _sharedBackdrop.screenSize) return _sharedBackdrop.screenSize.height
        return wallpaperItem ? wallpaperItem.height : 0
    }
    readonly property bool _desktopPaused: glass.desktopWidget
        && typeof RenderingState !== "undefined"
        && (!!RenderingState.desktopHidden || !!RenderingState.covered)
    readonly property bool _animatedWallpaper: !glass._desktopPaused && (glass.realtimeRefraction
        || (typeof GlassWallpaper !== "undefined" && GlassWallpaper.videoActive))
    readonly property bool active: wallpaperItem !== null && _sourceW > 0 && _sourceH > 0

    property real _offX: 0
    property real _offY: 0
    function updateGeometry() {
        if (!wallpaperItem || _sourceW <= 0 || _sourceH <= 0) return
        let px = 0, py = 0
        if (coordRoot !== null) {
            const p = glass.mapToItem(coordRoot, 0, 0)
            px = p.x; py = p.y
            if (glass.backdropSource === null && _sharedBackdrop && _sameWindow) {
                px += (_sharedBackdrop.windowPosition ? _sharedBackdrop.windowPosition.x : 0)
                py += (_sharedBackdrop.windowPosition ? _sharedBackdrop.windowPosition.y : 0)
            }
        }
        if (px !== _offX || py !== _offY) {
            _offX = px; _offY = py
            if (!_animatedWallpaper && !glass._useSharedBlur && wallpaperTex.sourceItem !== null) wallpaperTex.scheduleUpdate()
            markDirty()
        }
    }

    property bool _dirtyBurst: false
    function markDirty() { _dirtyBurst = true; settleTimer.restart() }
    Timer { id: settleTimer; interval: 250; onTriggered: glass._dirtyBurst = false }
    property var _watchedAncestors: []
    function _disconnectAncestors() {
        for (let i = 0; i < _watchedAncestors.length; i++) {
            const a = _watchedAncestors[i]
            if (!a) continue
            try { a.xChanged.disconnect(glass.updateGeometry) } catch (e) {}
            try { a.yChanged.disconnect(glass.updateGeometry) } catch (e) {}
            try { a.widthChanged.disconnect(glass.updateGeometry) } catch (e) {}
            try { a.heightChanged.disconnect(glass.updateGeometry) } catch (e) {}
        }
        _watchedAncestors = []
    }
    function _connectAncestors() {
        _disconnectAncestors()
        const list = []
        let cur = glass.parent
        let depth = 0
        while (cur && depth < 16) {
            try {
                cur.xChanged.connect(glass.updateGeometry)
                cur.yChanged.connect(glass.updateGeometry)
                cur.widthChanged.connect(glass.updateGeometry)
                cur.heightChanged.connect(glass.updateGeometry)
                list.push(cur)
            } catch (e) {}
            if (cur === glass.coordRoot) break
            cur = cur.parent
            depth++
        }
        _watchedAncestors = list
    }
    readonly property string _sharedBlurId: "lgt_" + Math.random().toString(36).slice(2)
    property var _sharedBlurEntry: null
    readonly property bool _wantSharedBlur: glass._blurActive
        && glass.blurAlgorithm === 0
        && glass.coordRoot !== null
        && glass.wallpaperItem !== null
    readonly property bool _useSharedBlur: glass._wantSharedBlur
        && glass._sharedBlurEntry !== null
        && glass._sharedBlurEntry.item !== null
    function _syncSharedBlur() {
        if (!glass._wantSharedBlur) {
            if (glass._sharedBlurEntry) {
                SharedBlur.release(glass._sharedBlurEntry, glass._sharedBlurId)
                glass._sharedBlurEntry = null
            }
            return
        }
        const cur = glass._sharedBlurEntry
        if (cur && cur.root === glass.coordRoot && cur.wp === glass.wallpaperItem
                && cur.mirror === !!glass.mirrorBackdropY && cur.shaderDir === glass._resolvedShaderDir) {
            cur.item.sourceW = glass._sourceW
            cur.item.sourceH = glass._sourceH
            cur.item.setConsumerLive(glass._sharedBlurId, !glass._desktopPaused && glass._animatedWallpaper)
            return
        }
        if (cur) {
            SharedBlur.release(cur, glass._sharedBlurId)
            glass._sharedBlurEntry = null
        }
        const next = SharedBlur.acquire(
            glass.coordRoot, glass.wallpaperItem, glass.mirrorBackdropY,
            glass._resolvedShaderDir, glass._sourceW, glass._sourceH)
        glass._sharedBlurEntry = next
        if (next && next.item) {
            next.item.setConsumerLive(glass._sharedBlurId, !glass._desktopPaused && glass._animatedWallpaper)
        }
    }
    on_WantSharedBlurChanged: _syncSharedBlur()
    onWallpaperItemChanged: { updateGeometry(); _syncSharedBlur() }
    on_SourceWChanged: if (_sharedBlurEntry && _sharedBlurEntry.item) _sharedBlurEntry.item.sourceW = _sourceW
    on_SourceHChanged: if (_sharedBlurEntry && _sharedBlurEntry.item) _sharedBlurEntry.item.sourceH = _sourceH
    on_DesktopPausedChanged: if (_sharedBlurEntry && _sharedBlurEntry.item) _sharedBlurEntry.item.setConsumerLive(glass._sharedBlurId, !glass._desktopPaused && glass._animatedWallpaper)
    on_AnimatedWallpaperChanged: if (_sharedBlurEntry && _sharedBlurEntry.item) _sharedBlurEntry.item.setConsumerLive(glass._sharedBlurId, !glass._desktopPaused && glass._animatedWallpaper)

    onParentChanged: { _connectAncestors(); updateGeometry() }
    onCoordRootChanged: { _connectAncestors(); updateGeometry(); _syncSharedBlur() }
    Timer {
        interval: 16
        repeat: true
        running: glass._dirtyBurst && !glass.solidMode && glass.active && glass.visible && !glass._desktopPaused && glass.width > 0 && glass.height > 0
        onTriggered: glass.updateGeometry()
    }
    Component.onCompleted: { _connectAncestors(); updateGeometry(); _syncSharedBlur(); markDirty() }
    Component.onDestruction: {
        _disconnectAncestors()
        if (glass._sharedBlurEntry) {
            SharedBlur.release(glass._sharedBlurEntry, glass._sharedBlurId)
            glass._sharedBlurEntry = null
        }
    }

    readonly property bool _directSource: glass.wallpaperItem !== null
        && glass.wallpaperItem.toString().indexOf("ShaderEffectSource") >= 0
    readonly property var _effectiveWallpaperTex: glass._directSource ? glass.wallpaperItem : wallpaperTex
    readonly property bool _chainLive: glass._blurActive && !glass._desktopPaused && (glass._animatedWallpaper || glass._dirtyBurst)

    readonly property real _widgetW: Math.max(1, glass.width)
    readonly property real _widgetH: Math.max(1, glass.height)
    readonly property vector2d _texel: Qt.vector2d(1.0 / _widgetW, 1.0 / _widgetH)
    readonly property vector2d _sizePx: Qt.vector2d(_widgetW, _widgetH)

    // --- Glyph mask -> Gaussian coverage ramp -> SDF + normal (event-driven, NOT 60 FPS!) ---
    function refreshMask() {
        maskBurst.restart()
    }
    property bool _maskLive: true
    Timer {
        id: maskBurst
        interval: 220
        running: true
        onTriggered: glass._maskLive = false
    }
    onWidthChanged: { glass._maskLive = true; maskBurst.restart() }
    onHeightChanged: { glass._maskLive = true; maskBurst.restart() }
    onRefractThicknessChanged: { glass._maskLive = true; maskBurst.restart() }
    onMaskSourceChanged: { glass._maskLive = true; maskBurst.restart() }

    ShaderEffectSource {
        id: maskSrc; anchors.fill: parent; opacity: 0
        sourceItem: glass.maskSource; live: glass._maskLive; hideSource: false; smooth: true
        textureSize: Qt.size(Math.round(glass._widgetW), Math.round(glass._widgetH))
    }
    ShaderEffect {
        id: maskBlurH; anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "blur_h.frag.qsb")
        property variant source: maskSrc
        property real radiusPx: glass._sdfBlurPx
        property vector2d sourceSizePx: glass._sizePx
    }
    ShaderEffectSource {
        id: maskBlurHTex; anchors.fill: parent; opacity: 0
        sourceItem: maskBlurH; live: glass._maskLive; hideSource: true; smooth: true
        textureSize: Qt.size(Math.round(glass._widgetW), Math.round(glass._widgetH))
    }
    ShaderEffect {
        id: maskBlurV; anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "blur_v.frag.qsb")
        property variant source: maskBlurHTex
        property real radiusPx: glass._sdfBlurPx
        property vector2d sourceSizePx: glass._sizePx
    }
    ShaderEffectSource {
        id: maskBlurTex; anchors.fill: parent; opacity: 0
        sourceItem: maskBlurV; live: glass._maskLive; hideSource: true; smooth: true
        textureSize: Qt.size(Math.round(glass._widgetW), Math.round(glass._widgetH))
    }
    ShaderEffect {
        id: sdfPass; anchors.fill: parent; visible: false
        fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "glyph_sdf.frag.qsb")
        property variant src: maskBlurTex
        property size size: Qt.size(glass._widgetW, glass._widgetH)
        property vector2d texel: glass._texel
        property real sdfRange: glass._sdfRange
        property real fastSDF: 1.0
        property real rampScale: glass._sdfBlurPx * 2.0
        property real gradStepPx: Math.max(2.0, glass._sdfBlurPx * 0.5)
    }
    ShaderEffectSource {
        id: sdfTexSrc; anchors.fill: parent; opacity: 0
        sourceItem: sdfPass; live: glass._maskLive; hideSource: true; smooth: true
        textureSize: Qt.size(Math.round(glass._widgetW), Math.round(glass._widgetH))
    }

    // --- Wallpaper capture & optional Dual Kawase (0) / Gaussian (1) blur ---
    ShaderEffectSource {
        id: wallpaperTex; anchors.fill: parent; opacity: 0
        sourceItem: (glass.solidMode || glass._directSource || glass._useSharedBlur) ? null : glass.wallpaperItem
        live: !glass.solidMode && !glass._directSource && !glass._useSharedBlur && glass._animatedWallpaper
        hideSource: false; smooth: true; mipmap: true
        textureMirroring: glass.mirrorBackdropY ? ShaderEffectSource.MirrorVertically : ShaderEffectSource.NoMirroring
        onSourceItemChanged: if (sourceItem !== null) scheduleUpdate()
    }

    readonly property bool _blurActive: !glass.solidMode && glass.blurRadius > 0 && glass.active
    readonly property vector2d _uvOff: glass.active
        ? Qt.vector2d(glass._offX / Math.max(1, glass._sourceW), glass._offY / Math.max(1, glass._sourceH))
        : Qt.vector2d(0, 0)
    readonly property vector2d _uvSc: glass.active
        ? Qt.vector2d(glass.width / Math.max(1, glass._sourceW), glass.height / Math.max(1, glass._sourceH))
        : Qt.vector2d(1, 1)

    Component {
        id: kawaseBlurComp
        Item {
            anchors.fill: parent
            readonly property var output: up1Tex
            ShaderEffect {
                id: cropPass; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "crop.frag.qsb")
                property variant source: glass._effectiveWallpaperTex
                property vector2d uvOffset: glass._uvOff
                property vector2d uvScale: glass._uvSc
            }
            ShaderEffectSource {
                id: cropTex; anchors.fill: parent; opacity: 0
                sourceItem: cropPass; live: glass._chainLive; hideSource: true; smooth: true
            }
            ShaderEffect {
                id: down1; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "kawase_down.frag.qsb")
                property variant source: cropTex
                property vector2d halfpixel: Qt.vector2d(0.5 / glass._widgetW, 0.5 / glass._widgetH)
            }
            ShaderEffectSource {
                id: down1Tex; anchors.fill: parent; opacity: 0
                sourceItem: down1; live: glass._chainLive; hideSource: true; smooth: true
                textureSize: Qt.size(Math.max(1, Math.round(glass._widgetW / 2)), Math.max(1, Math.round(glass._widgetH / 2)))
            }
            ShaderEffect {
                id: up1; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "kawase_up.frag.qsb")
                property variant source: down1Tex
                property vector2d halfpixel: Qt.vector2d(0.5 / glass._widgetW, 0.5 / glass._widgetH)
            }
            ShaderEffectSource {
                id: up1Tex; anchors.fill: parent; opacity: 0
                sourceItem: up1; live: glass._chainLive; hideSource: true; smooth: true
                textureSize: Qt.size(Math.round(glass._widgetW), Math.round(glass._widgetH))
            }
        }
    }

    Component {
        id: gaussianBlurComp
        Item {
            anchors.fill: parent
            readonly property var output: gaussianVTex
            readonly property size _gaussHalfSize: Qt.size(
                Math.max(1, Math.round(glass._widgetW / 2)),
                Math.max(1, Math.round(glass._widgetH / 2)))
            ShaderEffect {
                id: cropPass; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "crop.frag.qsb")
                property variant source: glass._effectiveWallpaperTex
                property vector2d uvOffset: glass._uvOff
                property vector2d uvScale: glass._uvSc
            }
            ShaderEffectSource {
                id: cropTex; anchors.fill: parent; opacity: 0
                sourceItem: cropPass; live: glass._chainLive; hideSource: true; smooth: true
            }
            ShaderEffect {
                id: gaussianDown; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "kawase_down.frag.qsb")
                property variant source: cropTex
                property vector2d halfpixel: Qt.vector2d(0.5 / glass._widgetW, 0.5 / glass._widgetH)
            }
            ShaderEffectSource {
                id: gaussianDownTex; anchors.fill: parent; opacity: 0
                sourceItem: gaussianDown; live: glass._chainLive; hideSource: true; smooth: true
                textureSize: _gaussHalfSize
            }
            ShaderEffect {
                id: gaussianH; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "blur_h.frag.qsb")
                property variant source: gaussianDownTex
                property real radiusPx: glass.blurRadius * 0.5
                property vector2d sourceSizePx: Qt.vector2d(_gaussHalfSize.width, _gaussHalfSize.height)
            }
            ShaderEffectSource {
                id: gaussianHTex; anchors.fill: parent; opacity: 0
                sourceItem: gaussianH; live: glass._chainLive; hideSource: true; smooth: true
                textureSize: _gaussHalfSize
            }
            ShaderEffect {
                id: gaussianV; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "blur_v.frag.qsb")
                property variant source: gaussianHTex
                property real radiusPx: glass.blurRadius * 0.5
                property vector2d sourceSizePx: Qt.vector2d(_gaussHalfSize.width, _gaussHalfSize.height)
            }
            ShaderEffectSource {
                id: gaussianVTex; anchors.fill: parent; opacity: 0
                sourceItem: gaussianV; live: glass._chainLive; hideSource: true; smooth: true
                textureSize: _gaussHalfSize
            }
        }
    }

    Loader {
        id: blurLoader
        anchors.fill: parent
        active: glass._blurActive && !glass._useSharedBlur
        sourceComponent: glass.blurAlgorithm === 1 ? gaussianBlurComp : kawaseBlurComp
    }

    readonly property bool _fallback: !glass.solidMode && (!glass.active || glassShader.status === ShaderEffect.Error)

    ShaderEffect {
        id: glassShader
        anchors.fill: parent
        visible: true
        fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "liquidglasstext.frag.qsb")

        property variant backdrop: glass._useSharedBlur
            ? glass._sharedBlurEntry.item.output
            : (glass._blurActive
                ? (blurLoader.item ? blurLoader.item.output : glass._effectiveWallpaperTex)
                : glass._effectiveWallpaperTex)
        property variant sdfTex: sdfTexSrc
        property variant maskTex: maskSrc
        property size size: Qt.size(glass._widgetW, glass._widgetH)
        property real refractThickness: glass.solidMode ? 0.0 : glass.refractThickness
        property real refractIOR: glass.refractIOR
        property real refractScale: glass.solidMode ? 0.0 : glass.refractScale
        property real chromaStrength: glass.solidMode ? 0.0 : glass.chromaStrength
        property real sdfRange: glass._sdfRange
        property real solidMode: glass.solidMode ? 1.0 : 0.0
        property real fallbackMode: glass._fallback ? 1.0 : 0.0
        property real fallbackOpacity: glass.fallbackOpacity
        property vector4d tint: glass.solidMode
            ? Qt.vector4d(glass.solidColor.r, glass.solidColor.g, glass.solidColor.b, 1.0)
            : Qt.vector4d(glass.tint.r, glass.tint.g, glass.tint.b, glass.tintAlpha)
        property real specStrength: glass.specEnabled ? glass.specStrength : 0.0
        property vector2d uvOffset: (glass._blurActive && !glass._useSharedBlur) ? Qt.vector2d(0, 0) : glass._uvOff
        property vector2d uvScale: (glass._blurActive && !glass._useSharedBlur) ? Qt.vector2d(1, 1) : glass._uvSc
    }
}
