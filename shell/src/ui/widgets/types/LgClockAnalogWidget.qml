// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/clock-analog/contents/ui/main.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// Adapted for Quickshell / Quickintosh on 2026-12-27; KDE/Plasma dependencies replaced
// with Quickintosh services and Apple SF Pro Rounded replaced with bundled OFL DM Sans.

import QtQuick
import qs.services

WidgetBase {
    id: host
    fullBleed: true

    // Optional deterministic override for offscreen visual/geometry tests.
    property var simulatedDate: null

    readonly property bool isGlass: host.look ? host.look.glass : true
    readonly property bool isLight: host.look ? host.look.light : false
    readonly property string themeStyle: host.look ? host.look.theme : "glass"
    readonly property bool isSolidMode: themeStyle === "light" || themeStyle === "dark"

    // Reference: Glass uses white content; Solid Light flips dial ticks/numerals/hands
    // to dark on a white circular plate inside the dark #1A1B1E outer card.
    readonly property color dialColor: (isSolidMode && isLight)
        ? "#000000"
        : (isGlass ? "#ffffff" : (host.look ? host.look.primary : "#ffffff"))
    readonly property color foregroundColor: isSolidMode
        ? (isLight ? "#1A1B1E" : "#ffffff")
        : (isGlass ? "#ffffff" : (host.look ? host.look.primary : "#ffffff"))
    readonly property color discColor: isSolidMode
        ? (isLight ? "#ffffff" : "#343436")
        : (isGlass ? Qt.rgba(1, 1, 1, 0.20) : (isLight ? Qt.rgba(0, 0, 0, 0.12) : Qt.rgba(1, 1, 1, 0.20)))

    // Closest bundled free OFL font to SF Pro Rounded Medium (user widgetFont overrides).
    FontLoader {
        id: defaultNumeralFont
        source: Qt.resolvedUrl("../../../assets/fonts/creative/dmsans/DMSans[opsz,wght].ttf")
    }
    readonly property bool hasUserFont: !!(host.widgetData?.widgetFont && host.widgetData.widgetFont.length > 0)
    readonly property string numeralFont: hasUserFont ? host.widgetData.widgetFont : defaultNumeralFont.name

    property real _secondAngle: 0
    property real _minuteAngle: 0
    property real _hourAngle: 0

    readonly property bool reducedMotion: SettingsPreferences.accessibility.reduceMotion
    readonly property bool pauseTicks: host.simulatedDate !== null
        || host.isSnapshot
        || !host.visible
        || host.interactionPaused
        || (host.desktopWidget && RenderingState.desktopHidden)

    function _applyDate(d) {
        const sec = host.reducedMotion ? d.getSeconds() : (d.getSeconds() + d.getMilliseconds() / 1000)
        const min = d.getMinutes() + sec / 60
        const hr  = (d.getHours() % 12) + min / 60
        host._secondAngle = sec / 60 * 360
        host._minuteAngle = min / 60 * 360
        host._hourAngle   = hr / 12 * 360
    }

    onSimulatedDateChanged: {
        if (host.simulatedDate !== null)
            host._applyDate(host.simulatedDate)
        else
            host._applyDate(new Date())
    }
    onReducedMotionChanged: if (host.simulatedDate === null) host._applyDate(new Date())
    onVisibleChanged: if (host.visible && host.simulatedDate === null) host._applyDate(new Date())

    Timer {
        id: frameTimer
        interval: host.reducedMotion ? 1000 : 16
        repeat: true
        running: !host.pauseTicks
        onTriggered: host._applyDate(new Date())
        Component.onCompleted: host._applyDate(host.simulatedDate !== null ? host.simulatedDate : new Date())
    }

    // Reference solid card is always #1A1B1E (both dark and light appearance).
    Rectangle {
        anchors.fill: parent
        visible: host.isSolidMode
        radius: 22
        color: "#1A1B1E"
        border.width: 1
        border.color: "#1affffff"
    }

    // Clock face area inset 8% from the widget edge (matching reference).
    Item {
        id: face
        anchors.fill: parent
        anchors.margins: Math.min(host.width, host.height) * 0.08

        readonly property real r: Math.min(width, height) / 2
        readonly property real cx: width / 2
        readonly property real cy: height / 2

        Rectangle {
            id: faceBackground
            width: Math.min(parent.width, parent.height)
            height: width
            anchors.centerIn: parent
            radius: width / 2
            color: host.discColor
        }

        // --- Tick marks (pill-shaped, uniform width) ---
        Canvas {
            id: tickCanvas
            anchors.fill: parent
            antialiasing: true
            renderStrategy: Canvas.Immediate

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const cx = width / 2
                const cy = height / 2
                const r  = Math.min(width, height) / 2
                if (r <= 0) return

                const tickW   = r * 0.020
                const tickLen = r * 0.09
                const hw      = tickW / 2
                const outerR  = r - tickW * 2
                const innerR  = outerR - tickLen

                ctx.save()
                ctx.translate(cx, cy)

                for (let i = 0; i < 60; i++) {
                    const isMajor = (i % 5 === 0)
                    const alpha   = isMajor ? 0.75 : 0.30
                    ctx.fillStyle = Qt.rgba(
                        host.dialColor.r,
                        host.dialColor.g,
                        host.dialColor.b,
                        alpha
                    )

                    const angle = i * 6 * Math.PI / 180
                    ctx.save()
                    ctx.rotate(angle)

                    const x = -hw
                    const y = -outerR
                    const w = tickW
                    const h = tickLen
                    ctx.beginPath()
                    ctx.moveTo(x + hw, y)
                    ctx.arcTo(x + w, y,     x + w, y + h, hw)
                    ctx.arcTo(x + w, y + h, x,     y + h, hw)
                    ctx.arcTo(x,     y + h, x,     y,     hw)
                    ctx.arcTo(x,     y,     x + w, y,     hw)
                    ctx.closePath()
                    ctx.fill()

                    ctx.restore()
                }

                ctx.restore()
            }

            Connections {
                target: host
                function onDialColorChanged() { tickCanvas.requestPaint() }
            }
            onWidthChanged:  requestPaint()
            onHeightChanged: requestPaint()
        }

        // --- Hour numbers ---
        Repeater {
            model: 12

            delegate: Text {
                required property int index
                readonly property int num: index === 0 ? 12 : index
                readonly property real dist: face.r * 0.72
                readonly property real angle: (num / 12) * 2 * Math.PI
                x: face.cx + Math.sin(angle) * dist - width / 2
                y: face.cy - Math.cos(angle) * dist - height / 2
                text: num.toString()
                font.family: host.numeralFont
                font.pixelSize: Math.max(8, face.r * 0.17)
                font.weight: Font.Medium
                font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 550 })
                color: host.foregroundColor
                opacity: host.isGlass ? 0.85 : 1.0
                antialiasing: true
                renderType: Text.CurveRendering
            }
        }

        // Thin stem from pivot, then a wider pill with fully rounded ends.
        function _drawHand(ctx, angleDeg, totalLen, stemEnd, stemW, pillW, color) {
            ctx.save()
            ctx.rotate(angleDeg * Math.PI / 180)
            ctx.fillStyle = color

            const sw2 = stemW / 2
            ctx.beginPath()
            ctx.rect(-sw2, -stemEnd, stemW, stemEnd)
            ctx.fill()

            const pw2 = pillW / 2
            const pr  = pw2
            const pillTop    = -totalLen + pr
            const pillBottom = -stemEnd - pr

            ctx.beginPath()
            ctx.moveTo(pw2, pillBottom)
            ctx.lineTo(pw2, pillTop)
            ctx.arc(0, pillTop, pr, 0, Math.PI, true)
            ctx.lineTo(-pw2, pillBottom)
            ctx.arc(0, pillBottom, pr, Math.PI, 0, true)
            ctx.closePath()
            ctx.fill()

            ctx.restore()
        }

        // --- Hour and minute hands ---
        Canvas {
            id: handsCanvas
            anchors.fill: parent
            z: 8
            antialiasing: true
            renderStrategy: Canvas.Immediate

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const cx = width / 2
                const cy = height / 2
                const r  = Math.min(width, height) / 2
                if (r <= 0) return

                ctx.save()
                ctx.translate(cx, cy)

                const handColor = Qt.rgba(
                    host.foregroundColor.r,
                    host.foregroundColor.g,
                    host.foregroundColor.b,
                    host.isGlass ? 0.92 : 1.0
                )

                const tickW   = r * 0.020
                const tickLen = r * 0.09
                const outerR  = r - tickW * 2
                const innerR  = outerR - tickLen

                const minuteLen = (outerR + innerR) / 2
                const hourLen   = minuteLen * 0.65

                face._drawHand(ctx, host._hourAngle,
                    hourLen,
                    r * 0.15,
                    r * 0.0336,
                    r * 0.065,
                    handColor
                )

                face._drawHand(ctx, host._minuteAngle,
                    minuteLen,
                    r * 0.15,
                    r * 0.0336,
                    r * 0.065,
                    handColor
                )

                ctx.beginPath()
                ctx.arc(0, 0, r * 0.050, 0, 2 * Math.PI)
                ctx.fillStyle = handColor
                ctx.fill()

                ctx.restore()
            }

            Connections {
                target: host
                function on_HourAngleChanged()     { handsCanvas.requestPaint() }
                function on_MinuteAngleChanged()   { handsCanvas.requestPaint() }
                function onForegroundColorChanged() { handsCanvas.requestPaint() }
                function onIsGlassChanged()        { handsCanvas.requestPaint() }
            }
            onWidthChanged:  requestPaint()
            onHeightChanged: requestPaint()
        }

        // --- Second hand ---
        Canvas {
            id: secondCanvas
            anchors.fill: parent
            z: 10
            antialiasing: true
            renderStrategy: Canvas.Immediate

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const cx = width / 2
                const cy = height / 2
                const r  = Math.min(width, height) / 2
                if (r <= 0) return

                const tickW         = r * 0.020
                const len           = r - tickW * 2
                const counterWeight = r * 0.15
                const hw            = r * 0.007 * 1.3

                ctx.save()
                ctx.translate(cx, cy)
                ctx.rotate(host._secondAngle * Math.PI / 180)

                ctx.fillStyle = "#F6A029"
                ctx.beginPath()
                ctx.rect(-hw, -len, hw * 2, len + counterWeight)
                ctx.fill()

                ctx.restore()
            }

            Connections {
                target: host
                function on_SecondAngleChanged() { secondCanvas.requestPaint() }
            }
            onWidthChanged:  requestPaint()
            onHeightChanged: requestPaint()
        }

        // --- Center hinge dot (topmost) ---
        Canvas {
            id: hingeCanvas
            anchors.fill: parent
            z: 20
            antialiasing: true
            renderStrategy: Canvas.Immediate

            onPaint: {
                const ctx = getContext("2d")
                ctx.reset()
                const cx = width / 2
                const cy = height / 2
                const r  = Math.min(width, height) / 2
                if (r <= 0) return

                ctx.save()
                ctx.translate(cx, cy)

                ctx.beginPath()
                ctx.arc(0, 0, r * 0.035, 0, 2 * Math.PI)
                ctx.fillStyle = "#F6A029"
                ctx.fill()

                ctx.restore()
            }

            onWidthChanged:  requestPaint()
            onHeightChanged: requestPaint()
        }
    }
}
