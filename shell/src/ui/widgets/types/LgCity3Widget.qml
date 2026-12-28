// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/city-3/contents/ui/main.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).

import QtQuick
import Quickshell
import qs.services

WidgetBase {
    id: host
    fullBleed: true

    property var simulatedDate: null
    property Item backdropSource: null
    property Item backdropRoot: null
    property bool mirrorBackdropY: true
    property string shaderDirOverride: ""

    readonly property string themeStyle: host.look ? host.look.theme : "glass"
    readonly property bool isGlass: host.look ? host.look.glass : true
    readonly property bool isSolidMode: themeStyle === "light" || themeStyle === "dark"
    readonly property bool isLight: host.look ? host.look.light : false
    readonly property bool realLight: !host.isGlass && host.isLight
    readonly property color glassTint: (host.isGlass && host.isLight) ? "#ffffff" : "#000000"
    readonly property color foregroundColor: host.isGlass
        ? (host.isLight ? "#1A1B1E" : "#ffffff")
        : (host.isSolidMode ? (host.realLight ? "#1A1B1E" : "#ffffff")
                            : (host.look ? host.look.primary : "#ffffff"))
    readonly property color solidBgColor: host.realLight ? "#FFFFFF" : "#1A1B1E"

    FontLoader {
        id: defaultFont
        source: Qt.resolvedUrl("../../../assets/fonts/creative/rubik/Rubik[wght].ttf")
    }
    readonly property bool hasUserFont: !!(host.widgetData?.widgetFont && host.widgetData.widgetFont.length > 0)
    readonly property string fontName: hasUserFont ? host.widgetData.widgetFont : defaultFont.name

    LgWorldClock {
        id: world
        cities: host.widgetData?.worldCities || []
        needsSeconds: !host.isSnapshot
        smooth: !!host.widgetData?.lgSmoothSeconds
        active: host.visible && !host.interactionPaused
            && !(host.desktopWidget && typeof RenderingState !== "undefined" && (!!RenderingState.desktopHidden || !!RenderingState.covered))
        simulatedDate: host.simulatedDate
    }

    readonly property var _e: world.entries.length ? world.entries[0] : null
    readonly property real _hourAngle: _e ? _e.hourAngle : 0
    readonly property real _minuteAngle: _e ? _e.minuteAngle : 0
    readonly property real _secondAngle: world.sweepAngle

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
        tint: host.glassTint
        fallbackOpacity: (host.isGlass && host.isLight) ? 0.72 : 0.55
        solidMode: host.isSolidMode
        solidColor: host.solidBgColor
    }

    LgHourDial {
        anchors.fill: parent
        cornerRadius: glass.radius
        roundness: glass.roundness
        outerInset: 0.05
        tickLength: 0.026
        cornerOuterExtension: 0.012
        tickWidthPx: Math.max(1.2, 2.2 * Math.min(host.width, host.height) / 300)
        tickColor: host.foregroundColor
        baseOpacity: host.isGlass ? 0.24 : 0.30
        hourOpacity: host.isGlass ? 0.85 : 1.0
        hourCircleRadiusFrac: 0.699
    }

    Item {
        id: face
        anchors.fill: parent
        anchors.margins: Math.min(host.width, host.height) * 0.08
        readonly property real r: Math.min(width, height) / 2
        readonly property real fullR: Math.min(host.width, host.height) / 2
        readonly property real cx: width / 2
        readonly property real cy: height / 2

        Repeater {
            model: [{ num: 12, pos: 0 }, { num: 3, pos: 3 }, { num: 6, pos: 6 }, { num: 9, pos: 9 }]
            delegate: Text {
                required property var modelData
                readonly property real dist: face.r * 0.64
                readonly property real angle: (modelData.pos / 12) * 2 * Math.PI
                x: face.cx + Math.sin(angle) * dist - width / 2
                y: face.cy - Math.cos(angle) * dist - height / 2
                text: modelData.num.toString()
                font.family: host.fontName
                font.pixelSize: Math.max(10, face.r * 0.238)
                font.weight: host.hasUserFont ? Font.Medium : Font.Normal
                font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 420 })
                color: host.foregroundColor
                opacity: host.isGlass ? 0.85 : 1.0
            }
        }

        // Hour & minute hands (GPU-rotated)
        Item {
            id: handsLayer
            anchors.fill: parent
            anchors.margins: -Math.min(host.width, host.height) * 0.08
            z: 8
            opacity: host.isGlass ? 0.92 : 1.0
            layer.enabled: host.isGlass
            layer.smooth: true
            readonly property real r: face.fullR * 0.84
            readonly property real outerR: r - r * 0.020 * 2
            readonly property real innerR: outerR - r * 0.09
            readonly property real minuteLen: ((outerR + innerR) / 2) * 1.15
            readonly property real hourLen: minuteLen * 0.65
            readonly property real stemEnd: r * 0.15
            readonly property real stemW: r * 0.0336
            readonly property real pillW: r * 0.065

            Item {
                anchors.fill: parent
                transform: Rotation { origin.x: handsLayer.width / 2; origin.y: handsLayer.height / 2; angle: host._hourAngle }
                Rectangle { x: parent.width / 2 - handsLayer.stemW / 2; y: parent.height / 2 - handsLayer.stemEnd; width: handsLayer.stemW; height: handsLayer.stemEnd; color: host.foregroundColor; antialiasing: true }
                Rectangle { x: parent.width / 2 - handsLayer.pillW / 2; y: parent.height / 2 - handsLayer.hourLen; width: handsLayer.pillW; height: Math.max(0, handsLayer.hourLen - handsLayer.stemEnd); radius: handsLayer.pillW / 2; color: host.foregroundColor; antialiasing: true }
            }
            Item {
                anchors.fill: parent
                transform: Rotation { origin.x: handsLayer.width / 2; origin.y: handsLayer.height / 2; angle: host._minuteAngle }
                Rectangle { x: parent.width / 2 - handsLayer.stemW / 2; y: parent.height / 2 - handsLayer.stemEnd; width: handsLayer.stemW; height: handsLayer.stemEnd; color: host.foregroundColor; antialiasing: true }
                Rectangle { x: parent.width / 2 - handsLayer.pillW / 2; y: parent.height / 2 - handsLayer.minuteLen; width: handsLayer.pillW; height: Math.max(0, handsLayer.minuteLen - handsLayer.stemEnd); radius: handsLayer.pillW / 2; color: host.foregroundColor; antialiasing: true }
            }
            Rectangle { width: handsLayer.r * 0.100; height: width; radius: width / 2; anchors.centerIn: parent; color: host.foregroundColor; antialiasing: true }
        }

        // Second hand (GPU-rotated)
        Item {
            id: secondLayer
            anchors.fill: parent
            anchors.margins: -Math.min(host.width, host.height) * 0.08
            z: 10
            readonly property real r: face.fullR
            readonly property real len: r * 0.90
            readonly property real tail: r * 0.15 * 0.84
            readonly property real hw: r * 0.007 * 1.3 * 0.84

            Rectangle {
                x: secondLayer.width / 2 - secondLayer.hw
                y: secondLayer.height / 2 - secondLayer.len
                width: secondLayer.hw * 2
                height: secondLayer.len + secondLayer.tail
                color: "#F6A029"; antialiasing: true
                transform: Rotation { origin.x: secondLayer.hw; origin.y: secondLayer.len; angle: host._secondAngle }
            }
        }

        Rectangle { z: 20; width: face.r * 0.070; height: width; radius: width / 2; anchors.centerIn: parent; color: "#F6A029"; antialiasing: true }
    }

    readonly property real _faceR: (Math.min(host.width, host.height) / 2) * 0.84
    readonly property real _annoFont: Math.max(7, _faceR * 0.165)
    readonly property real _annoInset: _faceR * 0.40
    readonly property real _annoOpacity: (host.isGlass ? 0.55 : 1.0) * 0.55

    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height / 2 - host._annoInset - height / 2
        text: host._e ? host._e.code : ""
        font.family: host.fontName; font.pixelSize: host._annoFont
        font.weight: host.hasUserFont ? Font.Medium : Font.Normal
        font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 450 })
        color: host.foregroundColor; opacity: host._annoOpacity
    }
    Text {
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height / 2 + host._annoInset - height / 2
        text: host._e ? host._e.offsetLabel : ""
        font.family: host.fontName; font.pixelSize: host._annoFont
        font.weight: host.hasUserFont ? Font.Medium : Font.Normal
        font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 450 })
        color: host.foregroundColor; opacity: host._annoOpacity
    }
}
