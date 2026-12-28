// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/clock-analog-3/contents/ui/widget/HourDial.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// Static squircle-following 60-tick dial; repaints only on size/shape/color change.

import QtQuick

Item {
    id: root

    property real outerInset: 0.05
    property real tickLength: 0.026
    property real cornerOuterExtension: 0.012
    property real cornerRadius: 100
    property real roundness: 7.5
    property real baseOpacity: 0.24
    property real hourOpacity: 0.85
    property real tickWidthPx: 2.2
    property real hourWidthPx: tickWidthPx * 1.3225
    property color tickColor: "#ffffff"
    property real hourCircleRadiusFrac: 0.699

    readonly property real _minSide: Math.min(width, height)
    readonly property real _r: _minSide / 2

    property var _ticksOuter: []
    property var _ticksInner: []
    property var _hourInner: []

    function _squircleLevel(x, y, hw, hh, r, n) {
        const ax = Math.abs(x)
        const ay = Math.abs(y)
        const qx = ax - hw + r
        const qy = ay - hh + r
        if (qx <= 0 && qy <= 0) return Math.max(qx, qy) - r
        const mx = Math.max(qx, 0)
        const my = Math.max(qy, 0)
        const arc = Math.pow(Math.pow(mx, n) + Math.pow(my, n), 1 / n)
        return Math.min(Math.max(qx, qy), 0) + arc - r
    }

    function _squircleRayHit(cx, cy, dx, dy, hw, hh, r, n) {
        const tX = Math.abs(dx) > 1e-9 ? hw / Math.abs(dx) : Infinity
        const tY = Math.abs(dy) > 1e-9 ? hh / Math.abs(dy) : Infinity
        let tHi = Math.min(tX, tY)
        let tLo = 0
        for (let i = 0; i < 24; i++) {
            const tm = 0.5 * (tLo + tHi)
            if (_squircleLevel(tm * dx, tm * dy, hw, hh, r, n) < 0) tLo = tm
            else tHi = tm
        }
        const t = 0.5 * (tLo + tHi)
        return { x: cx + t * dx, y: cy + t * dy }
    }

    function _rebuild() {
        if (width <= 0 || height <= 0) return
        const cx = width / 2
        const cy = height / 2
        const outerInsetPx = outerInset * _minSide
        const innerPad = (outerInset + tickLength) * _minSide
        const cornerExtensionPx = cornerOuterExtension * _minSide
        const circleR = hourCircleRadiusFrac * _r

        const outer = new Array(60)
        const inner = new Array(60)
        const hourIn = new Array(60)

        for (let i = 0; i < 60; i++) {
            const rad = i * 6 * Math.PI / 180
            const dx = Math.sin(rad)
            const dy = -Math.cos(rad)
            const cornerBlend = 1 - Math.abs(Math.abs(dx) - Math.abs(dy))
            const tickOuterInsetPx = Math.max(0, outerInsetPx - cornerExtensionPx * cornerBlend)

            const outerHw = Math.max(1, width / 2 - tickOuterInsetPx)
            const outerHh = Math.max(1, height / 2 - tickOuterInsetPx)
            const outerR  = Math.max(0, cornerRadius - tickOuterInsetPx)

            const innerHw = Math.max(1, width / 2 - innerPad)
            const innerHh = Math.max(1, height / 2 - innerPad)
            const innerR  = Math.max(0, cornerRadius - innerPad)

            const oPt = _squircleRayHit(cx, cy, dx, dy, outerHw, outerHh, outerR, roundness)
            outer[i] = oPt
            inner[i] = _squircleRayHit(cx, cy, dx, dy, innerHw, innerHh, innerR, roundness)
            const circX = cx + dx * circleR
            const circY = cy + dy * circleR
            hourIn[i] = {
                x: circX + (oPt.x - circX) * 0.10,
                y: circY + (oPt.y - circY) * 0.10
            }
        }
        _ticksOuter = outer
        _ticksInner = inner
        _hourInner = hourIn
        canvas.requestPaint()
    }

    onWidthChanged: _rebuild()
    onHeightChanged: _rebuild()
    onOuterInsetChanged: _rebuild()
    onTickLengthChanged: _rebuild()
    onCornerOuterExtensionChanged: _rebuild()
    onCornerRadiusChanged: _rebuild()
    onRoundnessChanged: _rebuild()
    onHourCircleRadiusFracChanged: _rebuild()
    Component.onCompleted: _rebuild()

    onBaseOpacityChanged: canvas.requestPaint()
    onHourOpacityChanged: canvas.requestPaint()
    onTickWidthPxChanged: canvas.requestPaint()
    onHourWidthPxChanged: canvas.requestPaint()
    onTickColorChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent
        antialiasing: true
        renderStrategy: Canvas.Immediate

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            if (!root._ticksOuter || root._ticksOuter.length !== 60) return
            ctx.lineCap = "round"
            ctx.lineJoin = "round"
            for (let i = 0; i < 60; i++) {
                const isHour = (i % 5 === 0)
                ctx.globalAlpha = isHour ? root.hourOpacity : root.baseOpacity
                ctx.lineWidth = isHour ? root.hourWidthPx : root.tickWidthPx
                ctx.strokeStyle = Qt.rgba(root.tickColor.r, root.tickColor.g, root.tickColor.b, 1)
                const o = root._ticksOuter[i]
                const ii = isHour ? root._hourInner[i] : root._ticksInner[i]
                ctx.beginPath()
                ctx.moveTo(ii.x, ii.y)
                ctx.lineTo(o.x, o.y)
                ctx.stroke()
            }
            ctx.globalAlpha = 1
        }
    }
}
