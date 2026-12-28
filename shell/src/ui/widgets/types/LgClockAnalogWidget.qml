// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/clock-analog/contents/ui/main.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// Adapted for Quickshell / Quickintosh on 2026-12-27; KDE/Plasma dependencies replaced
// with Quickintosh services + ported LgLiquidGlass shader pipeline. Apple SF Pro Rounded
// replaced with bundled SIL OFL Rubik (wght=420).

import QtQuick
import Quickshell
import qs.services

WidgetBase {
    id: host
    fullBleed: true

    // Optional deterministic overrides for headless visual/geometry tests.
    property var simulatedDate: null
    property Item backdropSource: null
    property Item backdropRoot: null
    property bool mirrorBackdropY: true
    property string shaderDirOverride: ""

    // Style resolution matching upstream MacOSColors + clock-analog/main.qml:
    //   isGlass: translucent liquid glass shader; content stays white on dark glass,
    //            near-black on light glass (and ticks remain white on glass per ref lines 34-37).
    //   isSolid: opaque #1A1B1E outer card by default (or glass when lgOpaqueBackground=false),
    //            inner circular disc flips #ffffff (light) / #343436 (dark).
    readonly property string themeStyle: host.look ? host.look.theme : "glass"
    readonly property bool isGlass: host.look ? host.look.glass : true
    readonly property bool isSolidMode: themeStyle === "light" || themeStyle === "dark"
    readonly property bool isLight: host.look ? host.look.light : false
    readonly property bool realLight: !host.isGlass && host.isLight

    readonly property bool opaqueBackground: host.widgetData?.lgOpaqueBackground !== false
    readonly property color glassTint: (host.isGlass && host.isLight) ? "#ffffff" : "#000000"
    readonly property color foregroundColor: host.isGlass
        ? (host.isLight ? "#1A1B1E" : "#ffffff")
        : (host.isSolidMode ? (host.realLight ? "#1A1B1E" : "#ffffff")
                            : (host.look ? host.look.primary : "#ffffff"))
    // Matches clock-analog/main.qml lines 34-37: dial ticks track realLight (black only in solid light).
    readonly property color dialColor: host.realLight ? "#000000" : "#ffffff"
    readonly property color discColor: host.isGlass
        ? Qt.rgba(1, 1, 1, 0.10)
        : (host.realLight ? "#ffffff" : "#343436")

    // Closest bundled free OFL font to SF Pro Rounded Medium (user widgetFont overrides).
    FontLoader {
        id: defaultNumeralFont
        source: Qt.resolvedUrl("../../../assets/fonts/creative/rubik/Rubik[wght].ttf")
    }
    readonly property bool hasUserFont: !!(host.widgetData?.widgetFont && host.widgetData.widgetFont.length > 0)
    readonly property string numeralFont: hasUserFont ? host.widgetData.widgetFont : defaultNumeralFont.name

    property real _secondAngle: 0
    property real _minuteAngle: 0
    property real _hourAngle: 0

    readonly property bool reducedMotion: SettingsPreferences.accessibility.reduceMotion
    // Once a second, like the other clocks. The continuous sweep redraws the desktop on every frame.
    readonly property bool stepped: host.reducedMotion || !host.widgetData?.lgSmoothSeconds
    readonly property bool pauseTicks: host.simulatedDate !== null
        || host.isSnapshot
        || !host.visible
        || host.interactionPaused
        || (host.desktopWidget && typeof RenderingState !== "undefined" && (!!RenderingState.desktopHidden || !!RenderingState.covered))

    property int _lastHandSec: -1
    function _applyDate(d, exact) {
        const sec = host.stepped ? d.getSeconds() : (d.getSeconds() + d.getMilliseconds() / 1000)
        host._secondAngle = sec / 60 * 360
        // Only invalidate the cached handsLayer FBO once per second (minute/hour move < 0.2 px/s)
        if (exact || d.getSeconds() !== host._lastHandSec) {
            host._lastHandSec = d.getSeconds()
            const min = d.getMinutes() + sec / 60
            const hr  = (d.getHours() % 12) + min / 60
            host._minuteAngle = min / 60 * 360
            host._hourAngle   = hr / 12 * 360
        }
    }

    onSimulatedDateChanged: host._applyDate(host.simulatedDate !== null ? host.simulatedDate : new Date(), true)
    onSteppedChanged: if (host.simulatedDate === null) host._applyDate(new Date(), true)
    onVisibleChanged: if (host.visible && host.simulatedDate === null) host._applyDate(new Date(), true)
    onPauseTicksChanged: if (!host.pauseTicks && host.simulatedDate === null) host._applyDate(new Date(), true)

    FrameAnimation {
        running: !host.pauseTicks && !host.stepped
        onTriggered: host._applyDate(new Date(), false)
    }
    SystemClock {
        enabled: !host.pauseTicks && host.stepped
        precision: SystemClock.Seconds
        onDateChanged: host._applyDate(new Date(), false)
    }
    Component.onCompleted: host._applyDate(host.simulatedDate !== null ? host.simulatedDate : new Date(), true)

    // Ported liquid-glass shader pipeline (superellipse squircle + Dual Kawase / Gaussian blur +
    // Snell-on-a-dome edge refraction + chromatic dispersion + cursor-following specular).
    LgLiquidGlass {
        id: glass
        anchors.fill: parent
        visible: host.themeStyle !== "transparent"
        desktopWidget: host.desktopWidget
        backdropSource: host.backdropSource
        backdropRoot: host.backdropRoot
        mirrorBackdropY: host.mirrorBackdropY
        shaderDir: host.shaderDirOverride.length > 0 ? host.shaderDirOverride : (Quickshell.shellDir + "/assets/shaders/lg-glass/")

        radius: host.widgetData?.lgCornerRadius ?? 100
        roundness: host.widgetData?.lgRoundness ?? 7.5
        refractThickness: host.widgetData?.lgRefractThickness ?? 50
        refractIOR: host.widgetData?.lgRefractIOR ?? 1.70
        refractScale: host.widgetData?.lgRefractScale ?? 90
        tint: host.glassTint
        tintAlpha: (host.widgetData?.lgTintAlpha ?? 5) / 100
        chromaStrength: (host.widgetData?.lgChromaStrength ?? 30) / 100
        specStrength: (host.widgetData?.lgSpecStrength ?? 85) / 100
        blurRadius: host.widgetData?.lgBlurRadius ?? 2
        blurAlgorithm: host.widgetData?.lgBlurAlgorithm ?? 0
        realtimeRefraction: !!host.widgetData?.lgRealtimeRefraction
        fallbackOpacity: (host.isGlass && host.isLight) ? 0.72 : 0.55
        solidMode: host.isSolidMode && host.opaqueBackground
        solidColor: "#1A1B1E"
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
                font.weight: host.hasUserFont ? Font.Medium : Font.Normal
                font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 420 })
                color: host.foregroundColor
                opacity: host.isGlass ? 0.85 : 1.0
            }
        }

        // --- Hour and minute hands (GPU-rotated shapes; zero per-frame Canvas repaints) ---
        Item {
            id: handsLayer
            anchors.fill: parent
            z: 8
            opacity: host.isGlass ? 0.92 : 1.0
            layer.enabled: host.isGlass
            layer.smooth: true
            readonly property real r: Math.min(width, height) / 2
            readonly property real tickW: r * 0.020
            readonly property real tickLen: r * 0.09
            readonly property real outerR: r - tickW * 2
            readonly property real innerR: outerR - tickLen
            readonly property real minuteLen: (outerR + innerR) / 2
            readonly property real hourLen: minuteLen * 0.65
            readonly property real stemEnd: r * 0.15
            readonly property real stemW: r * 0.0336
            readonly property real pillW: r * 0.065
            readonly property color handColor: host.foregroundColor

            // Hour hand
            Item {
                anchors.fill: parent
                transform: Rotation {
                    origin.x: handsLayer.width / 2
                    origin.y: handsLayer.height / 2
                    angle: host._hourAngle
                }
                Rectangle {
                    x: parent.width / 2 - handsLayer.stemW / 2
                    y: parent.height / 2 - handsLayer.stemEnd
                    width: handsLayer.stemW
                    height: handsLayer.stemEnd
                    color: handsLayer.handColor
                    antialiasing: true
                }
                Rectangle {
                    x: parent.width / 2 - handsLayer.pillW / 2
                    y: parent.height / 2 - handsLayer.hourLen
                    width: handsLayer.pillW
                    height: Math.max(0, handsLayer.hourLen - handsLayer.stemEnd)
                    radius: handsLayer.pillW / 2
                    color: handsLayer.handColor
                    antialiasing: true
                }
            }

            // Minute hand
            Item {
                anchors.fill: parent
                transform: Rotation {
                    origin.x: handsLayer.width / 2
                    origin.y: handsLayer.height / 2
                    angle: host._minuteAngle
                }
                Rectangle {
                    x: parent.width / 2 - handsLayer.stemW / 2
                    y: parent.height / 2 - handsLayer.stemEnd
                    width: handsLayer.stemW
                    height: handsLayer.stemEnd
                    color: handsLayer.handColor
                    antialiasing: true
                }
                Rectangle {
                    x: parent.width / 2 - handsLayer.pillW / 2
                    y: parent.height / 2 - handsLayer.minuteLen
                    width: handsLayer.pillW
                    height: Math.max(0, handsLayer.minuteLen - handsLayer.stemEnd)
                    radius: handsLayer.pillW / 2
                    color: handsLayer.handColor
                    antialiasing: true
                }
            }

            // Center cap
            Rectangle {
                width: handsLayer.r * 0.100
                height: width
                radius: width / 2
                anchors.centerIn: parent
                color: handsLayer.handColor
                antialiasing: true
            }
        }

        // --- Second hand (GPU-rotated Rectangle; zero per-frame Canvas repaints) ---
        Item {
            id: secondLayer
            anchors.fill: parent
            z: 10
            readonly property real r: Math.min(width, height) / 2
            readonly property real tickW: r * 0.020
            readonly property real len: r - tickW * 2
            readonly property real counterWeight: r * 0.15
            readonly property real hw: r * 0.007 * 1.3

            Rectangle {
                x: secondLayer.width / 2 - secondLayer.hw
                y: secondLayer.height / 2 - secondLayer.len
                width: secondLayer.hw * 2
                height: secondLayer.len + secondLayer.counterWeight
                color: "#F6A029"
                antialiasing: true
                transform: Rotation {
                    origin.x: secondLayer.hw
                    origin.y: secondLayer.len
                    angle: host._secondAngle
                }
            }
        }

        // --- Center hinge dot (topmost) ---
        Rectangle {
            id: hingeDot
            z: 20
            width: face.r * 0.070
            height: width
            radius: width / 2
            anchors.centerIn: parent
            color: "#F6A029"
            antialiasing: true
        }
    }
}
