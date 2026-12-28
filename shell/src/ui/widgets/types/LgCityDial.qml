// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (city-1/ClockFace.qml & city-2/ClockFace.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// All ticks, numerals, hands and pivot use GPU primitives (zero per-frame Canvas redraws).

import QtQuick

Item {
    id: face

    readonly property real r: Math.min(width, height) / 2
    readonly property real cx: width / 2
    readonly property real cy: height / 2

    property real hourAngle: 0
    property real minuteAngle: 0
    property real secondAngle: 0
    property bool showSeconds: true
    property bool thickSecond: false

    // "perimeter" (60 ticks + 12 numerals), "numeralsOnly" (12 numerals), "hourLines" (12 pill lines)
    property string ringStyle: "perimeter"
    property string fontFamily: ""
    property bool hasUserFont: false

    property color discColor: Qt.rgba(1, 1, 1, 0.10)
    property bool discVisible: true
    property color markColor: "#ffffff"
    property real numeralOpacity: 0.85
    property real tickMajorOpacity: 0.75
    property real tickMinorOpacity: 0.30
    property real handOpacity: 0.92
    property color secondColor: "#F6A029"

    readonly property bool _perimeter: ringStyle === "perimeter"
    readonly property bool _numeralsOnly: ringStyle === "numeralsOnly"
    readonly property bool _hourLines: ringStyle === "hourLines"

    readonly property real tickW: r * 0.020
    readonly property real tickLen: r * 0.09
    readonly property real outerR: r - tickW * 2
    readonly property real innerR: outerR - tickLen
    readonly property real minuteLen: (outerR + innerR) / 2
    readonly property real hourLen: minuteLen * 0.65

    // Circular plate
    Rectangle {
        width: Math.min(parent.width, parent.height)
        height: width
        anchors.centerIn: parent
        radius: width / 2
        visible: face.discVisible
        color: face.discColor
    }

    // 60 perimeter ticks (1x1 City I) — static Canvas, repaints only on resize/color change
    Canvas {
        id: tickCanvas
        anchors.fill: parent
        visible: face._perimeter
        antialiasing: true
        renderStrategy: Canvas.Immediate
        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            if (!face._perimeter || face.r <= 0) return
            const cx = width / 2, cy = height / 2, r = Math.min(width, height) / 2
            const tw = r * 0.020, tl = r * 0.09, hw = tw / 2, oR = r - tw * 2
            ctx.save()
            ctx.translate(cx, cy)
            for (let i = 0; i < 60; i++) {
                ctx.fillStyle = Qt.rgba(face.markColor.r, face.markColor.g, face.markColor.b,
                    (i % 5 === 0) ? face.tickMajorOpacity : face.tickMinorOpacity)
                ctx.save()
                ctx.rotate(i * 6 * Math.PI / 180)
                ctx.beginPath()
                ctx.moveTo(-hw + hw, -oR)
                ctx.arcTo(hw, -oR, hw, -oR + tl, hw)
                ctx.arcTo(hw, -oR + tl, -hw, -oR + tl, hw)
                ctx.arcTo(-hw, -oR + tl, -hw, -oR, hw)
                ctx.arcTo(-hw, -oR, hw, -oR, hw)
                ctx.closePath()
                ctx.fill()
                ctx.restore()
            }
            ctx.restore()
        }
        onVisibleChanged: requestPaint()
        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        Connections {
            target: face
            function onMarkColorChanged() { tickCanvas.requestPaint() }
            function onTickMajorOpacityChanged() { tickCanvas.requestPaint() }
            function onTickMinorOpacityChanged() { tickCanvas.requestPaint() }
        }
    }

    // 12 pill hour lines (City II) — GPU Rectangles
    Repeater {
        model: face._hourLines ? 12 : 0
        delegate: Rectangle {
            required property int index
            readonly property real lw: (face.r * 0.0336) * 0.9 * 1.15 * 1.35
            readonly property real ll: face.hourLen * 0.40 * 0.90 * 1.10
            x: face.cx - lw / 2
            y: face.cy - face.outerR
            width: lw
            height: ll
            radius: lw / 2
            color: face.markColor
            opacity: face.tickMajorOpacity
            antialiasing: true
            transform: Rotation {
                origin.x: lw / 2
                origin.y: face.outerR
                angle: index * 30
            }
        }
    }

    // 12 hour numerals (City I)
    Repeater {
        model: (face._perimeter || face._numeralsOnly) ? 12 : 0
        delegate: Text {
            required property int index
            readonly property int num: index === 0 ? 12 : index
            readonly property real dist: face.r * (face._perimeter ? 0.72 : 0.80)
            readonly property real angle: (num / 12) * 2 * Math.PI
            x: face.cx + Math.sin(angle) * dist - width / 2
            y: face.cy - Math.cos(angle) * dist - height / 2
            text: num.toString()
            font.family: face.fontFamily
            font.pixelSize: Math.max(6, face.r * 0.17)
            font.weight: face.hasUserFont ? Font.Medium : Font.Normal
            font.variableAxes: face.hasUserFont ? ({}) : ({ "wght": 420 })
            color: face.markColor
            opacity: face.numeralOpacity
        }
    }

    // Hour & minute hands (GPU-rotated; single-alpha layer when translucent)
    Item {
        id: handsLayer
        anchors.fill: parent
        z: 8
        opacity: face.handOpacity
        layer.enabled: face.handOpacity < 0.99
        layer.smooth: true
        readonly property real stemEnd: face.r * 0.15
        readonly property real stemW: face.r * 0.0336
        readonly property real pillW: face.r * 0.065

        Item {
            anchors.fill: parent
            transform: Rotation { origin.x: face.cx; origin.y: face.cy; angle: face.hourAngle }
            Rectangle {
                x: face.cx - handsLayer.stemW / 2; y: face.cy - handsLayer.stemEnd
                width: handsLayer.stemW; height: handsLayer.stemEnd
                color: face.markColor; antialiasing: true
            }
            Rectangle {
                x: face.cx - handsLayer.pillW / 2; y: face.cy - face.hourLen
                width: handsLayer.pillW; height: Math.max(0, face.hourLen - handsLayer.stemEnd)
                radius: handsLayer.pillW / 2
                color: face.markColor; antialiasing: true
            }
        }
        Item {
            anchors.fill: parent
            transform: Rotation { origin.x: face.cx; origin.y: face.cy; angle: face.minuteAngle }
            Rectangle {
                x: face.cx - handsLayer.stemW / 2; y: face.cy - handsLayer.stemEnd
                width: handsLayer.stemW; height: handsLayer.stemEnd
                color: face.markColor; antialiasing: true
            }
            Rectangle {
                x: face.cx - handsLayer.pillW / 2; y: face.cy - face.minuteLen
                width: handsLayer.pillW; height: Math.max(0, face.minuteLen - handsLayer.stemEnd)
                radius: handsLayer.pillW / 2
                color: face.markColor; antialiasing: true
            }
        }
        Rectangle {
            width: face.r * 0.100; height: width; radius: width / 2
            anchors.centerIn: parent
            color: face.markColor; antialiasing: true
        }
    }

    // Second hand (GPU-rotated)
    Item {
        id: secWrap
        anchors.fill: parent
        z: 10
        visible: face.showSeconds
        readonly property real hw: face.r * 0.007 * (face._perimeter && !face.thickSecond ? 1.0 : 2.0)
        readonly property real len: face.outerR
        readonly property real tail: face.r * 0.15

        Rectangle {
            x: face.cx - secWrap.hw
            y: face.cy - secWrap.len
            width: secWrap.hw * 2
            height: secWrap.len + secWrap.tail
            color: face.secondColor
            antialiasing: true
            transform: Rotation { origin.x: secWrap.hw; origin.y: secWrap.len; angle: face.secondAngle }
        }
    }

    // Center hinge dot
    Rectangle {
        z: 20
        width: face.r * 0.070; height: width; radius: width / 2
        anchors.centerIn: parent
        color: face.showSeconds ? face.secondColor : face.markColor
        opacity: face.showSeconds ? 1.0 : face.handOpacity
        antialiasing: true
    }
}
