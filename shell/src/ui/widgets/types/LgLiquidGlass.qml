// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (1-common/components/LiquidGlass.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// Adapted for Quickshell / Quickintosh on 2026-12-27; Plasma wallpaperGraphicsObject,
// Kirigami.Theme and ResumeWatcher replaced with Quickintosh's WidgetState.desktopBackdrop
// (which captures static and animated wallpapers via AnimatedBackdrop / WallpaperCrossfade).

import QtQuick
import Quickshell
import qs.services
import "lgSharedBlur.js" as SharedBlur

Item {
    id: glass

    // Optional widgetData object; binds lg_* appearance sliders directly from shared defaults.
    property var widgetConfig: null

    // Shape (shared defaults match the approved lg_clock_analog glass)
    property real radius: widgetConfig?.lgCornerRadius ?? 100
    property real roundness: widgetConfig?.lgRoundness ?? 7.5

    // Snell-on-a-dome edge refraction (shared approved defaults for all lg_* widgets)
    property real refractThickness: widgetConfig?.lgRefractThickness ?? 50
    property real refractIOR: widgetConfig?.lgRefractIOR ?? 1.70
    property real refractScale: widgetConfig?.lgRefractScale ?? 90
    property color tint: "#000000"
    property real tintAlpha: (widgetConfig?.lgTintAlpha ?? 5) / 100
    property real chromaStrength: (widgetConfig?.lgChromaStrength ?? 30) / 100

    // Blur spread in widget pixels; 0 = disabled.
    property real blurRadius: widgetConfig?.lgBlurRadius ?? 2
    // 0 = Dual Kawase (fast), 1 = Gaussian (smoother, heavier).
    property int blurAlgorithm: widgetConfig?.lgBlurAlgorithm ?? 0

    // Border specular (cursor-following primary + antipodal secondary).
    property bool specEnabled: true
    property real specStrength: (widgetConfig?.lgSpecStrength ?? 85) / 100

    // Continuous wallpaper sampling (automatically enabled for animated wallpapers).
    property bool realtimeRefraction: !!(widgetConfig?.lgRealtimeRefraction)

    property real fallbackOpacity: 0.55

    // Solid mode: opaque superellipse squircle with corner specular via the same shader.
    property bool solidMode: false
    property color solidColor: "#1A1B1E"
    property color solidColorBottom: "transparent"

    property vector4d overlayDarken: Qt.vector4d(0, 0, 0, 0)

    // Optional explicit backdrop source (for standalone previews / headless tests).
    // On the desktop, falls back automatically to WidgetState.desktopBackdrop.glyphSource.
    property Item backdropSource: null
    property Item backdropRoot: null
    // When feeding a regular Item (e.g. wallpaper Image), match upstream LiquidGlass.qml
    // by mirroring vertically in OpenGL FBO capture so refraction aligns right-side up.
    property bool mirrorBackdropY: true
    property bool desktopWidget: false

    // Compiled shader directory (shell/build.py compiles src/assets/shaders/lg-glass/*.frag).
    property string shaderDir: Quickshell.shellDir + "/assets/shaders/lg-glass/"
    readonly property string _resolvedShaderDir: glass.shaderDir.length > 0
        ? glass.shaderDir : (Quickshell.shellDir + "/assets/shaders/lg-glass/")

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

    readonly property bool _animatedWallpaper: {
        if (glass._desktopPaused) return false
        if (glass.realtimeRefraction) return true
        if (typeof GlassWallpaper !== "undefined" && GlassWallpaper.videoActive) return true
        return false
    }

    readonly property bool active: wallpaperItem !== null && _sourceW > 0 && _sourceH > 0

    property real _offX: 0
    property real _offY: 0
    function updateGeometry() {
        if (!wallpaperItem || _sourceW <= 0 || _sourceH <= 0) return
        let px = 0, py = 0
        if (coordRoot !== null) {
            const p = glass.mapToItem(coordRoot, 0, 0)
            px = p.x
            py = p.y
            if (glass.backdropSource === null && _sharedBackdrop && _sameWindow) {
                px += (_sharedBackdrop.windowPosition ? _sharedBackdrop.windowPosition.x : 0)
                py += (_sharedBackdrop.windowPosition ? _sharedBackdrop.windowPosition.y : 0)
            } else if (glass.backdropSource === null && _sharedBackdrop && !_sameWindow) {
                // Gallery preview in another window: sample centered patch of the wallpaper.
                px = Math.max(0, (_sourceW - glass.width) * 0.5)
                py = Math.max(0, (_sourceH - glass.height) * 0.5)
            }
        }
        let moved = false
        if (px !== _offX) { _offX = px; moved = true }
        if (py !== _offY) { _offY = py; moved = true }
        if (moved && !_animatedWallpaper && !glass._useSharedBlur && wallpaperTex.sourceItem !== null) {
            wallpaperTex.scheduleUpdate()
        }
        if (moved) markDirty()
    }

    // --- Redraw gating (matches upstream LiquidGlass.qml) ---
    property bool _dirtyBurst: false
    function markDirty() {
        _dirtyBurst = true
        settleTimer.restart()
    }
    Timer {
        id: settleTimer
        interval: 250
        onTriggered: glass._dirtyBurst = false
    }

    // Recapture once when the shared wallpaper path changes.
    readonly property string _sharedWallpaperPath: (_sharedBackdrop && _sharedBackdrop.wallpaperPath !== undefined)
        ? String(_sharedBackdrop.wallpaperPath) : ""
    on_SharedWallpaperPathChanged: refreshWallpaperCapture()

    function refreshWallpaperCapture() {
        if (!solidMode && !_animatedWallpaper && active) {
            if (glass._useSharedBlur) {
                glass._sharedBlurEntry.item.refresh()
            } else if (glass.backdropSource === null || wallpaperTex.sourceItem !== null) {
                wallpaperTex.scheduleUpdate()
            }
            markDirty()
        }
    }

    // Shared screen-wide Dual Kawase (iters=1) blur cache across all lg_* widgets on the same wallpaper
    // (instantiates LgSharedBlur.qml lazily via lgSharedBlur.js).
    readonly property string _sharedBlurId: "lg_" + Math.random().toString(36).slice(2)
    property var _sharedBlurEntry: null
    readonly property bool _wantSharedBlur: glass._blurActive
        && glass.blurAlgorithm === 0
        && glass._blurIters === 1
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
    onCoordRootChanged: { _connectAncestors(); updateGeometry(); _syncSharedBlur() }
    on_SourceWChanged: if (_sharedBlurEntry && _sharedBlurEntry.item) _sharedBlurEntry.item.sourceW = _sourceW
    on_SourceHChanged: if (_sharedBlurEntry && _sharedBlurEntry.item) _sharedBlurEntry.item.sourceH = _sourceH
    on_DesktopPausedChanged: if (_sharedBlurEntry && _sharedBlurEntry.item) _sharedBlurEntry.item.setConsumerLive(glass._sharedBlurId, !glass._desktopPaused && glass._animatedWallpaper)
    on_AnimatedWallpaperChanged: {
        if (_sharedBlurEntry && _sharedBlurEntry.item) _sharedBlurEntry.item.setConsumerLive(glass._sharedBlurId, !glass._desktopPaused && glass._animatedWallpaper)
        markDirty()
        if (!_animatedWallpaper) refreshWallpaperCapture()
    }

    readonly property bool _chainLive: glass._blurActive
        && !glass._desktopPaused
        && (glass._animatedWallpaper || glass._dirtyBurst)

    onWidthChanged:  { updateGeometry(); markDirty() }
    onHeightChanged: { updateGeometry(); markDirty() }
    onXChanged:      updateGeometry()
    onYChanged:      updateGeometry()
    onBlurRadiusChanged:    markDirty()
    onBlurAlgorithmChanged: markDirty()
    onSolidModeChanged:     markDirty()
    onWallpaperItemChanged: { updateGeometry(); markDirty(); _syncSharedBlur(); refreshWallpaperCapture() }
    onActiveChanged: { updateGeometry(); markDirty() }
    onVisibleChanged: if (visible) { updateGeometry(); refreshWallpaperCapture() }

    // --- Cursor tracking for specular highlight ---
    property real _mouseU: -1
    property real _mouseV: -1
    property real _mouseFade: 0

    Behavior on _mouseFade {
        NumberAnimation { duration: 180; easing.type: Easing.OutQuad }
    }

    MouseArea {
        id: hoverArea
        anchors.fill: parent
        hoverEnabled: glass.specEnabled && !glass._desktopPaused
        acceptedButtons: Qt.NoButton
        propagateComposedEvents: true
        z: 50

        onPositionChanged: (mouse) => {
            glass._mouseU = mouse.x / Math.max(1, glass.width)
            glass._mouseV = mouse.y / Math.max(1, glass.height)
            glass._mouseFade = 1
        }
        onEntered: glass._mouseFade = 1
        onExited: {
            glass._mouseFade = 0
            glass._mouseU = -1
            glass._mouseV = -1
        }
    }

    // Track ancestor moves (dragging/relayout) via C++ signals with zero idle polling.
    // A 16 ms burst timer only runs briefly during active moves/resizes.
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
    onParentChanged: { _connectAncestors(); updateGeometry() }

    Timer {
        interval: 16
        repeat: true
        running: glass._dirtyBurst && !glass.solidMode && glass.active
            && glass.visible && glass.width > 0 && glass.height > 0
            && !glass._desktopPaused
        onTriggered: glass.updateGeometry()
    }
    Component.onCompleted: {
        _connectAncestors()
        updateGeometry()
        _syncSharedBlur()
        refreshWallpaperCapture()
    }
    Component.onDestruction: {
        _disconnectAncestors()
        if (glass._sharedBlurEntry) {
            SharedBlur.release(glass._sharedBlurEntry, glass._sharedBlurId)
            glass._sharedBlurEntry = null
        }
    }

    // When feeding a ShaderEffectSource (like WidgetState.desktopBackdrop.glyphSource),
    // we can sample it directly with zero extra full-screen copy!
    // When feeding a regular Item (e.g. standalone Image in tests), capture it via wallpaperTex.
    readonly property bool _directSource: glass.wallpaperItem !== null
        && glass.wallpaperItem.toString().indexOf("ShaderEffectSource") >= 0
    readonly property var _effectiveWallpaperTex: glass._directSource ? glass.wallpaperItem : wallpaperTex

    ShaderEffectSource {
        id: wallpaperTex
        anchors.fill: parent
        opacity: 0
        sourceItem: (glass.solidMode || glass._directSource || glass._useSharedBlur) ? null : glass.wallpaperItem
        live: !glass.solidMode && !glass._directSource && !glass._useSharedBlur && glass._animatedWallpaper
        hideSource: false
        recursive: false
        smooth: true
        mipmap: true
        textureMirroring: glass.mirrorBackdropY ? ShaderEffectSource.MirrorVertically : ShaderEffectSource.NoMirroring
        onSourceItemChanged: if (sourceItem !== null) scheduleUpdate()
        Connections {
            target: glass
            function onWidthChanged()  { if (!glass.solidMode && !glass._directSource && !glass._animatedWallpaper && wallpaperTex.sourceItem !== null) wallpaperTex.scheduleUpdate() }
            function onHeightChanged() { if (!glass.solidMode && !glass._directSource && !glass._animatedWallpaper && wallpaperTex.sourceItem !== null) wallpaperTex.scheduleUpdate() }
        }
    }

    readonly property bool _blurActive: !glass.solidMode && glass.blurRadius > 0 && glass.active

    readonly property int _maxBlurIters: glass._animatedWallpaper ? 4 : 6
    readonly property int _blurIters: {
        if (!_blurActive) return 0
        const r = glass.blurRadius
        let iters
        if (r <= 2) iters = 1
        else if (r <= 4) iters = 2
        else if (r <= 8) iters = 3
        else if (r <= 16) iters = 4
        else if (r <= 32) iters = 5
        else iters = 6
        return Math.min(iters, _maxBlurIters)
    }

    readonly property vector2d _uvOff: glass.active
        ? Qt.vector2d(glass._offX / Math.max(1, glass._sourceW),
                      glass._offY / Math.max(1, glass._sourceH))
        : Qt.vector2d(0, 0)
    readonly property vector2d _uvSc: glass.active
        ? Qt.vector2d(glass.width  / Math.max(1, glass._sourceW),
                      glass.height / Math.max(1, glass._sourceH))
        : Qt.vector2d(1, 1)

    readonly property real _widgetW: Math.max(1, glass.width)
    readonly property real _widgetH: Math.max(1, glass.height)

    // --- Lazy blur pipelines: only instantiate the active algorithm/depth ---
    Component {
        id: kawase1Comp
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
                textureSize: Qt.size(Math.max(1, Math.round(glass._widgetW / 2)),
                                     Math.max(1, Math.round(glass._widgetH / 2)))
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
        id: kawaseDeepComp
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
                textureSize: Qt.size(Math.max(1, Math.round(glass._widgetW / 2)),
                                     Math.max(1, Math.round(glass._widgetH / 2)))
            }
            ShaderEffect {
                id: down2; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "kawase_down.frag.qsb")
                property variant source: down1Tex
                property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down1Tex.textureSize.width),
                                                          0.5 / Math.max(1, down1Tex.textureSize.height))
            }
            ShaderEffectSource {
                id: down2Tex; anchors.fill: parent; opacity: 0
                sourceItem: glass._blurIters >= 2 ? down2 : null
                live: glass._chainLive; hideSource: true; smooth: true
                textureSize: Qt.size(Math.max(1, Math.round(glass._widgetW / 4)),
                                     Math.max(1, Math.round(glass._widgetH / 4)))
            }
            ShaderEffect {
                id: down3; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "kawase_down.frag.qsb")
                property variant source: down2Tex
                property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down2Tex.textureSize.width),
                                                          0.5 / Math.max(1, down2Tex.textureSize.height))
            }
            ShaderEffectSource {
                id: down3Tex; anchors.fill: parent; opacity: 0
                sourceItem: glass._blurIters >= 3 ? down3 : null
                live: glass._chainLive; hideSource: true; smooth: true
                textureSize: Qt.size(Math.max(1, Math.round(glass._widgetW / 8)),
                                     Math.max(1, Math.round(glass._widgetH / 8)))
            }
            ShaderEffect {
                id: down4; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "kawase_down.frag.qsb")
                property variant source: down3Tex
                property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down3Tex.textureSize.width),
                                                          0.5 / Math.max(1, down3Tex.textureSize.height))
            }
            ShaderEffectSource {
                id: down4Tex; anchors.fill: parent; opacity: 0
                sourceItem: glass._blurIters >= 4 ? down4 : null
                live: glass._chainLive; hideSource: true; smooth: true
                textureSize: Qt.size(Math.max(1, Math.round(glass._widgetW / 16)),
                                     Math.max(1, Math.round(glass._widgetH / 16)))
            }
            ShaderEffect {
                id: down5; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "kawase_down.frag.qsb")
                property variant source: down4Tex
                property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down4Tex.textureSize.width),
                                                          0.5 / Math.max(1, down4Tex.textureSize.height))
            }
            ShaderEffectSource {
                id: down5Tex; anchors.fill: parent; opacity: 0
                sourceItem: glass._blurIters >= 5 ? down5 : null
                live: glass._chainLive; hideSource: true; smooth: true
                textureSize: Qt.size(Math.max(1, Math.round(glass._widgetW / 32)),
                                     Math.max(1, Math.round(glass._widgetH / 32)))
            }
            ShaderEffect {
                id: down6; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "kawase_down.frag.qsb")
                property variant source: down5Tex
                property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down5Tex.textureSize.width),
                                                          0.5 / Math.max(1, down5Tex.textureSize.height))
            }
            ShaderEffectSource {
                id: down6Tex; anchors.fill: parent; opacity: 0
                sourceItem: glass._blurIters >= 6 ? down6 : null
                live: glass._chainLive; hideSource: true; smooth: true
                textureSize: Qt.size(Math.max(1, Math.round(glass._widgetW / 64)),
                                     Math.max(1, Math.round(glass._widgetH / 64)))
            }
            ShaderEffect {
                id: up6; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "kawase_up.frag.qsb")
                property variant source: down6Tex
                property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down5Tex.textureSize.width),
                                                          0.5 / Math.max(1, down5Tex.textureSize.height))
            }
            ShaderEffectSource {
                id: up6Tex; anchors.fill: parent; opacity: 0
                sourceItem: glass._blurIters >= 6 ? up6 : null
                live: glass._chainLive; hideSource: true; smooth: true
                textureSize: down5Tex.textureSize
            }
            ShaderEffect {
                id: up5; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "kawase_up.frag.qsb")
                property variant source: glass._blurIters >= 6 ? up6Tex : down5Tex
                property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down4Tex.textureSize.width),
                                                          0.5 / Math.max(1, down4Tex.textureSize.height))
            }
            ShaderEffectSource {
                id: up5Tex; anchors.fill: parent; opacity: 0
                sourceItem: glass._blurIters >= 5 ? up5 : null
                live: glass._chainLive; hideSource: true; smooth: true
                textureSize: down4Tex.textureSize
            }
            ShaderEffect {
                id: up4; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "kawase_up.frag.qsb")
                property variant source: glass._blurIters >= 5 ? up5Tex : down4Tex
                property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down3Tex.textureSize.width),
                                                          0.5 / Math.max(1, down3Tex.textureSize.height))
            }
            ShaderEffectSource {
                id: up4Tex; anchors.fill: parent; opacity: 0
                sourceItem: glass._blurIters >= 4 ? up4 : null
                live: glass._chainLive; hideSource: true; smooth: true
                textureSize: down3Tex.textureSize
            }
            ShaderEffect {
                id: up3; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "kawase_up.frag.qsb")
                property variant source: glass._blurIters >= 4 ? up4Tex : down3Tex
                property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down2Tex.textureSize.width),
                                                          0.5 / Math.max(1, down2Tex.textureSize.height))
            }
            ShaderEffectSource {
                id: up3Tex; anchors.fill: parent; opacity: 0
                sourceItem: glass._blurIters >= 3 ? up3 : null
                live: glass._chainLive; hideSource: true; smooth: true
                textureSize: down2Tex.textureSize
            }
            ShaderEffect {
                id: up2; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "kawase_up.frag.qsb")
                property variant source: glass._blurIters >= 3 ? up3Tex : down2Tex
                property vector2d halfpixel: Qt.vector2d(0.5 / Math.max(1, down1Tex.textureSize.width),
                                                          0.5 / Math.max(1, down1Tex.textureSize.height))
            }
            ShaderEffectSource {
                id: up2Tex; anchors.fill: parent; opacity: 0
                sourceItem: glass._blurIters >= 2 ? up2 : null
                live: glass._chainLive; hideSource: true; smooth: true
                textureSize: down1Tex.textureSize
            }
            ShaderEffect {
                id: up1; anchors.fill: parent; visible: false
                fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "kawase_up.frag.qsb")
                property variant source: glass._blurIters >= 2 ? up2Tex : down1Tex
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
        id: gaussianComp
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
        sourceComponent: glass.blurAlgorithm === 1
            ? gaussianComp
            : (glass._blurIters >= 2 ? kawaseDeepComp : kawase1Comp)
    }

    // --- Final liquid-glass shader ---
    ShaderEffect {
        id: glassShader
        anchors.fill: parent
        visible: glass.solidMode || glass.active
        fragmentShader: Qt.resolvedUrl(glass._resolvedShaderDir + "liquidglass.frag.qsb")

        property variant backdrop: glass._useSharedBlur
            ? glass._sharedBlurEntry.item.output
            : (glass._blurActive
                ? (blurLoader.item ? blurLoader.item.output : glass._effectiveWallpaperTex)
                : glass._effectiveWallpaperTex)
        property size size: Qt.size(glass._widgetW, glass._widgetH)
        property real radius: glass.radius
        property real roundness: glass.roundness
        property real refractThickness: glass.solidMode ? 0.0 : glass.refractThickness
        property real refractIOR: glass.refractIOR
        property real refractScale: glass.solidMode ? 0.0 : glass.refractScale
        property real chromaStrength: glass.solidMode ? 0.0 : glass.chromaStrength
        property vector4d tint: glass.solidMode
            ? Qt.vector4d(glass.solidColor.r, glass.solidColor.g, glass.solidColor.b, 1.0)
            : Qt.vector4d(glass.tint.r, glass.tint.g, glass.tint.b, glass.tintAlpha)
        property vector4d tintBottom: glass.solidMode && glass.solidColorBottom.a > 0
            ? Qt.vector4d(glass.solidColorBottom.r, glass.solidColorBottom.g, glass.solidColorBottom.b, 1.0)
            : Qt.vector4d(0, 0, 0, 0)

        property vector2d mousePos: Qt.vector2d(glass._mouseU, glass._mouseV)
        property real mouseFade: glass._mouseFade
        property real specStrength: glass.specEnabled ? glass.specStrength : 0.0
        property vector4d overlayDarken: glass.overlayDarken

        property vector2d uvOffset: (glass._blurActive && !glass._useSharedBlur)
            ? Qt.vector2d(0, 0) : glass._uvOff
        property vector2d uvScale: (glass._blurActive && !glass._useSharedBlur)
            ? Qt.vector2d(1, 1) : glass._uvSc
    }

    // Fallback when backdrop is unavailable or the liquid-glass shader fails to compile.
    Rectangle {
        id: fallback
        anchors.fill: parent
        visible: (!glass.solidMode && !glass.active) || glassShader.status === ShaderEffect.Error
        color: glass.solidMode ? glass.solidColor : glass.tint
        opacity: glass.solidMode ? 1.0 : glass.fallbackOpacity
        radius: Math.min(glass.radius, Math.min(width, height) * 0.24)
        border.width: glass.solidMode ? 0 : 1
        border.color: Qt.rgba(1, 1, 1, 0.22)
    }
}
