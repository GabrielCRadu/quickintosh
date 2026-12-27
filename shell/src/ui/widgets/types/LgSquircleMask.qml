// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/photos/contents/ui/widget/SquircleMask.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// Static superellipse mask matching LgLiquidGlass corners; repaints only on size/radius/roundness change.

import QtQuick

Item {
    id: mask

    property real cornerRadius: 100
    property real roundness: 7.5

    layer.enabled: true
    visible: false

    onCornerRadiusChanged: canvas.requestPaint()
    onRoundnessChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            const w = width, h = height
            if (w <= 0 || h <= 0) return
            const r = Math.min(mask.cornerRadius, w / 2, h / 2)
            const n = Math.max(mask.roundness, 2.0)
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
            ctx.fillStyle = "white"
            ctx.fill()
        }
    }
}
