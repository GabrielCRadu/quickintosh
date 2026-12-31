// SPDX-License-Identifier: GPL-3.0-only
// Liquid Bluetooth desktop widget (lg_bluetooth) for Quickintosh.
// Uses shared LgLiquidGlass pipeline, Quickintosh's BluetoothState service,
// bundled SIL OFL DM Sans, and original sculpted glass Bluetooth SVG icon.

import QtQuick
import QtQuick.Effects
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
    property var mockConnected: undefined // Array of device names, e.g. ["AirPods Pro", "MX Master 3"]

    readonly property string themeStyle: host.look ? host.look.theme : "glass"
    readonly property bool isGlass: host.look ? host.look.glass : true
    readonly property bool isSolidMode: themeStyle === "light" || themeStyle === "dark"
    readonly property bool isLight: host.look ? host.look.light : false

    // Closest bundled free OFL font; user widgetFont overrides.
    FontLoader {
        id: dmSans
        source: Qt.resolvedUrl("../../../assets/fonts/creative/dmsans/DMSans[opsz,wght].ttf")
    }
    readonly property bool hasUserFont: !!(host.widgetData?.widgetFont && host.widgetData.widgetFont.length > 0)
    readonly property string fontName: hasUserFont ? host.widgetData.widgetFont : dmSans.name

    // BluetoothState bindings (with safe mock overrides for testing)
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

    // Shared liquid-glass pipeline (matches approved lg_* defaults and bevel)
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
        solidColor: host.isLight ? "#e8eef7" : "#11243f"
        solidColorBottom: host.isLight ? "#cfd8e3" : "#28282f"
    }

    // Static superellipse-clipped blue radial glow (+ subtle edge bevel matching LgLiquidGlass).
    // Repaints only on size, cornerRadius, roundness, style, or BT state changes (zero per-frame redraws).
    Canvas {
        id: glowLayer
        anchors.fill: parent
        visible: host.themeStyle !== "transparent"
        antialiasing: true

        readonly property real cornerR: glass.radius
        readonly property real superN: glass.roundness
        readonly property real glowStrength: host.btEnabled ? 1.0 : (host.hasAdapter ? 0.28 : 0.14)

        onCornerRChanged: requestPaint()
        onSuperNChanged: requestPaint()
        onGlowStrengthChanged: requestPaint()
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
            _superellipsePath(ctx, w, h, cornerR, superN)
            ctx.clip()

            const gs = glowStrength
            if (host.isSolidMode && !host.isLight) {
                // Dark navy-to-charcoal diagonal base gradient underneath the radial glow
                const base = ctx.createLinearGradient(0, 0, w, h)
                base.addColorStop(0.0, "#143d6b")
                base.addColorStop(0.50, "#202a3d")
                base.addColorStop(1.0, "#3e3c43")
                ctx.fillStyle = base
                ctx.fillRect(0, 0, w, h)
            }

            // Luminous cerulean sky-blue radial glow from the top-left corner fading diagonally down-right
            const gx = w * 0.24
            const gy = h * 0.14
            const gr = Math.max(w, h) * 0.84
            const glow = ctx.createRadialGradient(gx, gy, 0, gx, gy, gr)
            if (host.isGlass) {
                glow.addColorStop(0.00, Qt.rgba(0.18, 0.66, 0.99, 0.92 * gs))
                glow.addColorStop(0.24, Qt.rgba(0.15, 0.56, 0.92, 0.72 * gs))
                glow.addColorStop(0.48, Qt.rgba(0.12, 0.43, 0.74, 0.40 * gs))
                glow.addColorStop(0.74, Qt.rgba(0.10, 0.30, 0.54, 0.12 * gs))
                glow.addColorStop(1.00, Qt.rgba(0.10, 0.30, 0.54, 0.0))
            } else {
                glow.addColorStop(0.00, Qt.rgba(0.18, 0.65, 0.99, 0.94 * gs))
                glow.addColorStop(0.26, Qt.rgba(0.14, 0.54, 0.89, 0.74 * gs))
                glow.addColorStop(0.52, Qt.rgba(0.11, 0.37, 0.66, 0.38 * gs))
                glow.addColorStop(0.82, Qt.rgba(0.10, 0.24, 0.44, 0.10 * gs))
                glow.addColorStop(1.00, Qt.rgba(0.10, 0.24, 0.44, 0.0))
            }
            ctx.fillStyle = glow
            ctx.fillRect(0, 0, w, h)

            // Crisp thin light bevel rim on top of the glow (strongest at top-left & bottom-right)
            ctx.restore()
            ctx.save()
            ctx.translate(0.75, 0.75)
            _superellipsePath(ctx, w - 1.5, h - 1.5, Math.max(0, cornerR - 0.75), superN)
            const rim = ctx.createLinearGradient(0, 0, w, h)
            rim.addColorStop(0.00, Qt.rgba(0.88, 0.96, 1.0, 0.88))
            rim.addColorStop(0.25, Qt.rgba(0.74, 0.90, 1.0, 0.38))
            rim.addColorStop(0.52, Qt.rgba(1.0, 1.0, 1.0, 0.20))
            rim.addColorStop(0.78, Qt.rgba(1.0, 0.97, 0.93, 0.38))
            rim.addColorStop(1.00, Qt.rgba(1.0, 0.98, 0.95, 0.82))
            ctx.strokeStyle = rim
            ctx.lineWidth = 1.6
            ctx.stroke()
            ctx.restore()
        }
    }

    // Proportional layout helpers (all relative to square card side)
    readonly property real s: Math.min(host.width, host.height)
    readonly property real ox: (host.width - s) * 0.5
    readonly property real oy: (host.height - s) * 0.5
    readonly property real glyphH: s * 0.42
    readonly property real glyphW: glyphH * (96.0 / 158.0)
    readonly property real titlePx: Math.max(9, Math.round(s * 0.104))
    readonly property real statusPx: Math.max(7, Math.round(s * 0.076))
    readonly property real dotPx: Math.max(4, Math.round(s * 0.044))

    // 3D glossy translucent ice-blue Bluetooth glass symbol
    Item {
        id: glyphWrap
        x: host.ox + host.s * 0.14
        y: host.oy + host.s * 0.11
        width: host.glyphW
        height: host.glyphH
        opacity: host.btEnabled ? 1.0 : (host.hasAdapter ? 0.52 : 0.36)
        Behavior on opacity { NumberAnimation { duration: 180 } }

        Image {
            id: btRaw
            anchors.fill: parent
            source: Qt.resolvedUrl("../../../assets/icons/lg-bluetooth/bluetooth-glass.svg")
            sourceSize: Qt.size(Math.max(32, Math.ceil(width * 2)), Math.max(48, Math.ceil(height * 2)))
            fillMode: Image.PreserveAspectFit
            smooth: true
            visible: false
        }

        // Soft floating drop shadow + crisp vector glass glyph
        MultiEffect {
            anchors.fill: parent
            source: btRaw
            shadowEnabled: true
            shadowColor: Qt.rgba(0.01, 0.06, 0.16, 0.58)
            shadowBlur: 0.42
            shadowHorizontalOffset: host.s * 0.016
            shadowVerticalOffset: host.s * 0.022
            saturation: host.btEnabled ? 0.0 : -0.75
        }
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

    // Status row: dot + state / device name + "+N" (left 11%, vertical centre 84%, ~8% size)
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
                : (host.isSolidMode && host.isLight ? Qt.rgba(0.1, 0.11, 0.12, 0.45) : Qt.rgba(0.74, 0.77, 0.82, 0.78))
        }

        Text {
            id: statusLabel
            anchors.verticalCenter: parent.verticalCenter
            readonly property real maxW: Math.max(0, parent.width - statusDot.width - parent.spacing - (extraLabel.visible ? extraLabel.implicitWidth + parent.spacing : 0))
            width: Math.min(implicitWidth, maxW)
            text: host.statusText
            color: (host.isSolidMode && host.isLight)
                ? Qt.rgba(0.1, 0.11, 0.12, 0.68)
                : (host.hasConnected ? Qt.rgba(0.95, 0.98, 1.0, 0.88) : Qt.rgba(0.84, 0.87, 0.91, 0.66))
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

    // Left-click toggles Bluetooth (never while editing/resizing/previewing widgets).
    MouseArea {
        anchors.fill: parent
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
