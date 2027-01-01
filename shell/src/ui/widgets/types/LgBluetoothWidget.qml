// SPDX-License-Identifier: GPL-3.0-only
// Liquid Bluetooth desktop widget (lg_bluetooth) for Quickintosh.
// Uses the exact shared LgLiquidGlass pipeline (same blur, tint, refraction, bevel
// and superellipse corners as the other lg_* widgets), Quickintosh's BluetoothState
// service (no polling, no device scanning), bundled SIL OFL DM Sans, and an original
// clear ice-blue glass Bluetooth SVG with a cached static blue shadow (zero MultiEffect
// or real-time blur/shadow passes).

import QtQuick
import Quickshell
import qs.services

WidgetBase {
    id: host
    fullBleed: true

    // Optional overrides for standalone/headless previews and state tests.
    property Item backdropSource: null
    property Item backdropRoot: null
    property bool mirrorBackdropY: true
    property string shaderDirOverride: ""
    property var mockAdapterPresent: undefined
    property var mockEnabled: undefined
    property var mockConnected: undefined // Array of device names, e.g. ["AirPods Pro", "MX Master"]

    readonly property string themeStyle: host.look ? host.look.theme : "glass"
    readonly property bool isGlass: host.look ? host.look.glass : true
    readonly property bool isSolidMode: themeStyle === "light" || themeStyle === "dark"
    readonly property bool isLight: host.look ? host.look.light : false

    // Bundled free OFL font; user widgetFont overrides.
    FontLoader {
        id: dmSans
        source: Qt.resolvedUrl("../../../assets/fonts/creative/dmsans/DMSans[opsz,wght].ttf")
    }
    readonly property bool hasUserFont: !!(host.widgetData?.widgetFont && host.widgetData.widgetFont.length > 0)
    readonly property string fontName: hasUserFont ? host.widgetData.widgetFont : dmSans.name

    // BluetoothState bindings (no polling, no device scanning)
    readonly property bool hasSvc: typeof BluetoothState !== "undefined"
    readonly property bool hasAdapter: host.mockAdapterPresent !== undefined
        ? !!host.mockAdapterPresent
        : (host.hasSvc && BluetoothState.adapter !== null)
    readonly property bool btEnabled: host.mockEnabled !== undefined
        ? (host.hasAdapter && !!host.mockEnabled)
        : (host.hasAdapter && BluetoothState.enabled)
    readonly property var connectedNames: {
        if (!host.btEnabled) return []
        if (host.mockConnected !== undefined && Array.isArray(host.mockConnected)) return host.mockConnected
        if (!host.hasSvc) return []
        return BluetoothState.devices
            .filter(d => d && d.connected)
            .map(d => String(d.name || I18n.tr("Device")))
    }
    readonly property int connectedCount: host.connectedNames.length
    readonly property bool hasConnected: host.btEnabled && host.connectedCount > 0
    readonly property string primaryDevice: host.hasConnected ? host.connectedNames[0] : ""
    readonly property string extraCountText: host.connectedCount > 1 ? (" +" + (host.connectedCount - 1)) : ""
    readonly property string statusText: {
        if (!host.hasAdapter) return I18n.tr("No Adapter")
        if (!host.btEnabled) return I18n.tr("Off")
        if (!host.hasConnected) return I18n.tr("No Devices")
        return host.primaryDevice
    }

    // Never toggle Bluetooth while editing, resizing, previewing, or browsing Edit Widgets.
    readonly property bool isEditing: host.interactionPaused
        || host.isSnapshot
        || (typeof WidgetState !== "undefined" && (Boolean(WidgetState.editingId) || Boolean(WidgetState.galleryZone) || Boolean(WidgetState.resizingId)))

    // Shared liquid-glass pipeline — exact same settings, bevel, blur, tint and corners as other lg_* widgets.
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
        tint: (host.isGlass && host.isLight) ? "#ffffff" : "#000000"
        fallbackOpacity: (host.isGlass && host.isLight) ? 0.72 : 0.55
        solidMode: host.isSolidMode
        solidColor: host.isLight ? "#e8eef7" : (host.btEnabled ? "#1c4a82" : (host.hasAdapter ? "#1b2433" : "#1c1f26"))
        solidColorBottom: host.isLight ? "#cfd8e3" : (host.btEnabled ? "#443a38" : "#28282f")
    }

    // Proportional layout helpers (all relative to square card side)
    readonly property real s: Math.min(host.width, host.height)
    readonly property real ox: (host.width - s) * 0.5
    readonly property real oy: (host.height - s) * 0.5
    readonly property real glyphH: s * 0.42
    readonly property real glyphW: glyphH * (96.0 / 158.0)
    readonly property real glyphX: host.ox + host.s * 0.14
    readonly property real glyphY: host.oy + host.s * 0.11
    readonly property real titlePx: Math.max(9, Math.round(s * 0.102))
    readonly property real statusPx: Math.max(7, Math.round(s * 0.075))
    readonly property real dotPx: Math.max(4, Math.round(s * 0.044))

    // Cached static superellipse-clipped glow layer (soft wide blue radial glow + subtle warm BR in solid mode).
    // Does NOT draw a duplicate bevel — LgLiquidGlass provides the exact approved card bevel and corners.
    // Repaints only on size/radius/roundness/style change; BT state toggles adjust GPU opacity only.
    Canvas {
        id: glowLayer
        anchors.fill: parent
        visible: host.themeStyle !== "transparent"
        opacity: host.btEnabled ? 1.0 : (host.hasAdapter ? 0.28 : 0.14)
        antialiasing: true

        readonly property real cornerR: glass.radius
        readonly property real superN: glass.roundness

        onCornerRChanged: requestPaint()
        onSuperNChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections {
            target: host
            function onIsGlassChanged() { glowLayer.requestPaint() }
            function onIsSolidModeChanged() { glowLayer.requestPaint() }
            function onIsLightChanged() { glowLayer.requestPaint() }
        }

        function _superellipsePath(ctx, w, h, radius, roundness) {
            const r = Math.min(Math.max(0, radius), w / 2, h / 2)
            const n = Math.max(roundness, 2.0)
            const steps = 32
            function cx(t) { return r * Math.pow(Math.abs(Math.cos(t)), 2.0 / n) }
            function cy(t) { return r * Math.pow(Math.abs(Math.sin(t)), 2.0 / n) }
            ctx.beginPath()
            ctx.moveTo(r, 0)
            ctx.lineTo(w - r, 0)
            for (let i = 1; i <= steps; i++) {
                const t = (1 - i / steps) * Math.PI / 2
                ctx.lineTo(w - r + cx(t), r - cy(t))
            }
            ctx.lineTo(w, h - r)
            for (let j = 1; j <= steps; j++) {
                const t2 = (1 - j / steps) * Math.PI / 2
                ctx.lineTo(w - r + cy(t2), h - r + cx(t2))
            }
            ctx.lineTo(r, h)
            for (let k = 1; k <= steps; k++) {
                const t3 = (1 - k / steps) * Math.PI / 2
                ctx.lineTo(r - cx(t3), h - r + cy(t3))
            }
            ctx.lineTo(0, r)
            for (let m = 1; m <= steps; m++) {
                const t4 = (1 - m / steps) * Math.PI / 2
                ctx.lineTo(r - cy(t4), r - cx(t4))
            }
            ctx.closePath()
        }

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const w = width, h = height
            if (w <= 0 || h <= 0) return

            ctx.save()
            // Exact superellipse matching LgLiquidGlass (no 1px dark seam at top-left)
            _superellipsePath(ctx, w, h, cornerR, superN)
            ctx.clip()

            // Soft diagonal warm charcoal lift at bottom-right in dark solid mode (no hard edge)
            if (host.isSolidMode && !host.isLight) {
                const br = ctx.createRadialGradient(w * 0.96, h * 0.96, 0, w * 0.96, h * 0.96, Math.max(w, h) * 0.85)
                br.addColorStop(0.00, Qt.rgba(0.32, 0.27, 0.25, 0.56))
                br.addColorStop(0.45, Qt.rgba(0.22, 0.20, 0.23, 0.26))
                br.addColorStop(1.00, Qt.rgba(0.16, 0.15, 0.19, 0.0))
                ctx.fillStyle = br
                ctx.fillRect(0, 0, w, h)
            }

            // Soft, wide cerulean blue radial glow centred behind the Bluetooth symbol (no hard circle)
            // Colours sampled from reference images (#1F92E2 / #229AE7 core -> #264879 navy -> transparent).
            const gx = host.glyphX + host.glyphW * 0.42
            const gy = host.glyphY + host.glyphH * 0.30
            const gr = Math.max(w, h) * 0.90
            const glow = ctx.createRadialGradient(gx, gy, 0, gx, gy, gr)
            if (host.isGlass) {
                glow.addColorStop(0.00, Qt.rgba(0.14, 0.62, 0.96, 0.88))
                glow.addColorStop(0.22, Qt.rgba(0.13, 0.56, 0.90, 0.68))
                glow.addColorStop(0.42, Qt.rgba(0.14, 0.44, 0.74, 0.38))
                glow.addColorStop(0.62, Qt.rgba(0.15, 0.31, 0.54, 0.16))
                glow.addColorStop(0.82, Qt.rgba(0.14, 0.24, 0.42, 0.04))
                glow.addColorStop(1.00, Qt.rgba(0.14, 0.24, 0.42, 0.0))
            } else {
                glow.addColorStop(0.00, Qt.rgba(0.12, 0.59, 0.96, 0.94))
                glow.addColorStop(0.24, Qt.rgba(0.14, 0.53, 0.89, 0.74))
                glow.addColorStop(0.46, Qt.rgba(0.13, 0.39, 0.68, 0.44))
                glow.addColorStop(0.68, Qt.rgba(0.13, 0.26, 0.47, 0.20))
                glow.addColorStop(0.88, Qt.rgba(0.14, 0.20, 0.36, 0.05))
                glow.addColorStop(1.00, Qt.rgba(0.14, 0.20, 0.36, 0.0))
            }
            ctx.fillStyle = glow
            ctx.fillRect(0, 0, w, h)
            ctx.restore()
        }
    }

    // Cached static soft blue drop shadow directly below the Bluetooth symbol.
    // Drawn once in a small Canvas using layered translucent sapphire strokes (zero MultiEffect, zero real-time blur).
    Canvas {
        id: glyphShadow
        readonly property real pad: Math.max(8, Math.round(host.s * 0.07))
        x: host.glyphX - pad
        y: host.glyphY - pad
        width: host.glyphW + pad * 2
        height: host.glyphH + pad * 2
        opacity: host.btEnabled ? 1.0 : (host.hasAdapter ? 0.38 : 0.20)
        antialiasing: true

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onPadChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            if (width <= 0 || height <= 0) return

            // Map SVG viewBox (8, 11, 96, 158) into glyph box with slight downward-right shadow offset
            const scX = host.glyphW / 96.0
            const scY = host.glyphH / 158.0
            const ox = pad - 8 * scX + host.s * 0.006
            const oy = pad - 11 * scY + host.s * 0.024

            function strokeRune(lw, color) {
                ctx.beginPath()
                ctx.moveTo(ox + 21 * scX, oy + 57 * scY)
                ctx.lineTo(ox + 91 * scX, oy + 122 * scY)
                ctx.lineTo(ox + 56 * scX, oy + 156 * scY)
                ctx.lineTo(ox + 56 * scX, oy + 24 * scY)
                ctx.lineTo(ox + 91 * scX, oy + 58 * scY)
                ctx.lineTo(ox + 21 * scX, oy + 123 * scY)
                ctx.lineCap = "round"
                ctx.lineJoin = "round"
                ctx.lineWidth = lw
                ctx.strokeStyle = color
                ctx.stroke()
            }

            // Layered soft sapphire-blue shadow below symbol (matches sampled #1A4780 shadow)
            const sc = (scX + scY) * 0.5
            strokeRune(42 * sc, Qt.rgba(0.05, 0.22, 0.49, 0.08))
            strokeRune(35 * sc, Qt.rgba(0.06, 0.25, 0.52, 0.12))
            strokeRune(29 * sc, Qt.rgba(0.07, 0.27, 0.55, 0.16))
            strokeRune(23 * sc, Qt.rgba(0.08, 0.29, 0.58, 0.20))
        }
    }

    // Clear ice-blue glass Bluetooth symbol (plain cached Image — zero MultiEffect / shader pass)
    Image {
        id: btGlyph
        x: host.glyphX
        y: host.glyphY
        width: host.glyphW
        height: host.glyphH
        source: Qt.resolvedUrl("../../../assets/icons/lg-bluetooth/bluetooth-glass.svg")
        sourceSize: Qt.size(Math.max(32, Math.ceil(width * 2)), Math.max(48, Math.ceil(height * 2)))
        fillMode: Image.PreserveAspectFit
        smooth: true
        opacity: host.btEnabled ? 1.0 : (host.hasAdapter ? 0.48 : 0.30)
    }

    // "Bluetooth" title (left 11%, vertical centre 72%, ~10% size, white semibold)
    Text {
        x: host.ox + host.s * 0.11
        width: host.s * 0.80
        y: host.oy + host.s * 0.72 - height / 2
        text: I18n.tr("Bluetooth")
        color: (host.isSolidMode && host.isLight) ? "#1a1b1e" : "#ffffff"
        font.family: host.fontName
        font.pixelSize: host.titlePx
        font.weight: host.hasUserFont ? Font.DemiBold : Font.Normal
        font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 600 })
        elide: Text.ElideRight
    }

    // Status row: dot + state / device name + "+N" (left 11%, vertical centre 84%, ~7.5% size)
    Row {
        x: host.ox + host.s * 0.11
        y: host.oy + host.s * 0.84 - height / 2
        width: host.s * 0.80
        spacing: Math.max(3, Math.round(host.s * 0.022))

        Rectangle {
            id: statusDot
            anchors.verticalCenter: parent.verticalCenter
            width: host.dotPx
            height: width
            radius: width / 2
            color: host.hasConnected ? "#64d2ff"
                : (host.isSolidMode && host.isLight ? Qt.rgba(0.1, 0.11, 0.12, 0.45) : Qt.rgba(0.68, 0.71, 0.76, 0.78))
        }

        Text {
            id: statusLabel
            anchors.verticalCenter: parent.verticalCenter
            readonly property real maxW: Math.max(0, parent.width - statusDot.width - parent.spacing - (extraLabel.visible ? extraLabel.implicitWidth + parent.spacing : 0))
            width: Math.min(implicitWidth, maxW)
            text: host.statusText
            textFormat: Text.PlainText // The device chooses its name.
            color: (host.isSolidMode && host.isLight)
                ? Qt.rgba(0.1, 0.11, 0.12, 0.68)
                : (host.hasConnected ? Qt.rgba(0.95, 0.98, 1.0, 0.88) : Qt.rgba(0.80, 0.82, 0.86, 0.64))
            font.family: host.fontName
            font.pixelSize: host.statusPx
            font.weight: host.hasUserFont ? Font.Normal : Font.Normal
            font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 450 })
            elide: Text.ElideRight
        }

        Text {
            id: extraLabel
            anchors.verticalCenter: parent.verticalCenter
            visible: host.extraCountText.length > 0
            text: host.extraCountText
            color: (host.isSolidMode && host.isLight)
                ? Qt.rgba(0.1, 0.11, 0.12, 0.68)
                : Qt.rgba(0.90, 0.95, 1.0, 0.78)
            font.family: host.fontName
            font.pixelSize: host.statusPx
            font.weight: host.hasUserFont ? Font.Medium : Font.Normal
            font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 500 })
        }
    }

    // A click on the symbol toggles Bluetooth (never while editing/resizing/previewing widgets). The rest of the
    // card does nothing: a stray click there must not disconnect a Bluetooth mouse or keyboard.
    MouseArea {
        anchors.fill: btGlyph
        anchors.margins: -host.s * 0.05
        enabled: !host.isEditing && host.hasAdapter
        acceptedButtons: Qt.LeftButton
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: {
            if (host.mockEnabled !== undefined) {
                host.mockEnabled = !host.mockEnabled
            } else if (host.hasSvc && BluetoothState.adapter) {
                BluetoothState.adapter.enabled = !BluetoothState.adapter.enabled
            }
        }
    }
}
