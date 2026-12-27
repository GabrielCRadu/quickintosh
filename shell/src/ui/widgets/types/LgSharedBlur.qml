// SPDX-License-Identifier: GPL-3.0-only
// Shared screen-wide Dual Kawase (blurRadius <= 2, iters = 1) backdrop blur cache.
// Lets all lg_* widgets over the same wallpaper sample a single blurred texture
// instead of running N separate (wallpaperTex + crop + down1 + up1) pipelines.

import QtQuick
import Quickshell

Item {
    id: root
    visible: true
    enabled: false
    opacity: 0
    z: -1000
    width: Math.max(1, Math.round(sourceW))
    height: Math.max(1, Math.round(sourceH))

    property Item wallpaperItem: null
    property bool mirrorBackdropY: true
    property string shaderDir: ""
    property real sourceW: 1
    property real sourceH: 1

    readonly property bool _directSource: root.wallpaperItem !== null
        && root.wallpaperItem.toString().indexOf("ShaderEffectSource") >= 0
    readonly property string _resolvedShaderDir: root.shaderDir.length > 0
        ? root.shaderDir : (Quickshell.shellDir + "/assets/shaders/lg-glass/")

    // Consumer tracking (keyed by JS owner id string)
    property var _liveMap: ({})
    property bool _anyLive: false
    property bool _dirtyBurst: true
    readonly property bool _chainLive: root._anyLive || root._dirtyBurst

    readonly property var output: up1Tex

    function _recomputeLive() {
        let live = false
        for (const k in root._liveMap) {
            if (root._liveMap[k]) { live = true; break }
        }
        root._anyLive = live
    }

    function setConsumerLive(ownerId, live) {
        const key = String(ownerId)
        const next = !!live
        if (root._liveMap[key] === next) return
        const m = root._liveMap
        if (next) m[key] = true
        else delete m[key]
        root._liveMap = m
        root._recomputeLive()
    }

    function removeConsumer(ownerId) {
        const key = String(ownerId)
        if (!(key in root._liveMap)) return
        const m = root._liveMap
        delete m[key]
        root._liveMap = m
        root._recomputeLive()
    }

    function markDirty() {
        root._dirtyBurst = true
        settleTimer.restart()
    }

    function refresh() {
        if (!root._directSource && wallpaperTex.sourceItem !== null && !root._anyLive) {
            wallpaperTex.scheduleUpdate()
        }
        root.markDirty()
    }

    onSourceWChanged: refresh()
    onSourceHChanged: refresh()
    onWallpaperItemChanged: refresh()
    Component.onCompleted: settleTimer.restart()

    Timer {
        id: settleTimer
        interval: 250
        onTriggered: root._dirtyBurst = false
    }

    ShaderEffectSource {
        id: wallpaperTex
        anchors.fill: parent
        opacity: 0
        sourceItem: root._directSource ? null : root.wallpaperItem
        live: !root._directSource && root._anyLive
        hideSource: false
        recursive: false
        smooth: true
        mipmap: true
        textureMirroring: root.mirrorBackdropY ? ShaderEffectSource.MirrorVertically : ShaderEffectSource.NoMirroring
        onSourceItemChanged: if (sourceItem !== null) { scheduleUpdate(); root.markDirty() }
    }

    readonly property var _srcTex: root._directSource ? root.wallpaperItem : wallpaperTex
    readonly property real _w: Math.max(1, root.sourceW)
    readonly property real _h: Math.max(1, root.sourceH)

    ShaderEffect {
        id: down1
        anchors.fill: parent
        visible: false
        fragmentShader: Qt.resolvedUrl(root._resolvedShaderDir + "kawase_down.frag.qsb")
        property variant source: root._srcTex
        property vector2d halfpixel: Qt.vector2d(0.5 / root._w, 0.5 / root._h)
    }
    ShaderEffectSource {
        id: down1Tex
        anchors.fill: parent
        opacity: 0
        sourceItem: root.wallpaperItem !== null ? down1 : null
        live: root._chainLive
        hideSource: true
        smooth: true
        textureSize: Qt.size(Math.max(1, Math.round(root._w / 2)),
                             Math.max(1, Math.round(root._h / 2)))
    }
    ShaderEffect {
        id: up1
        anchors.fill: parent
        visible: false
        fragmentShader: Qt.resolvedUrl(root._resolvedShaderDir + "kawase_up.frag.qsb")
        property variant source: down1Tex
        property vector2d halfpixel: Qt.vector2d(0.5 / root._w, 0.5 / root._h)
    }
    ShaderEffectSource {
        id: up1Tex
        anchors.fill: parent
        opacity: 0
        sourceItem: root.wallpaperItem !== null ? up1 : null
        live: root._chainLive
        hideSource: true
        smooth: true
        textureSize: Qt.size(Math.round(root._w), Math.round(root._h))
    }
}
