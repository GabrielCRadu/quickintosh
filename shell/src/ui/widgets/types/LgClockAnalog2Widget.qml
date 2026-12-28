// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/clock-analog-2/contents/ui/main.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// Adapted for Quickshell / Quickintosh; uses shared LgLiquidGlass and GPU-rotated shapes.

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

    readonly property bool opaqueBackground: host.widgetData?.lgOpaqueBackground !== false
    readonly property color glassTint: (host.isGlass && host.isLight) ? "#ffffff" : "#000000"
    readonly property color foregroundColor: host.isGlass
        ? (host.isLight ? "#1A1B1E" : "#ffffff")
        : (host.isSolidMode ? (host.realLight ? "#1A1B1E" : "#ffffff")
                            : (host.look ? host.look.primary : "#ffffff"))
    readonly property color discColor: host.isGlass
        ? Qt.rgba(1, 1, 1, 0.10)
        : (host.realLight ? "#ffffff" : "#343436")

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
        solidMode: host.isSolidMode && host.opaqueBackground
        solidColor: "#1A1B1E"
    }

    Item {
        id: face
        anchors.fill: parent
        anchors.margins: Math.min(host.width, host.height) * 0.08

        readonly property real r: Math.min(width, height) / 2
        readonly property real tickW: r * 0.020
        readonly property real tickLen: r * 0.09
        readonly property real outerR: r - tickW * 2
        readonly property real innerR: outerR - tickLen
        readonly property real minuteLen: (outerR + innerR) / 2
        readonly property real hourLen: minuteLen * 0.65
        readonly property real lineW: (r * 0.0336) * 0.9 * 1.15 * 1.35
        readonly property real lineLen: hourLen * 0.40 * 0.90 * 1.10

        Rectangle {
            id: faceBackground
            width: Math.min(parent.width, parent.height)
            height: width
            anchors.centerIn: parent
            radius: width / 2
            color: host.discColor
        }

        // 12 pill-shaped hour lines (GPU Rectangles — crisp at any scale, zero Canvas)
        Repeater {
            model: 12
            delegate: Rectangle {
                required property int index
                x: face.width / 2 - face.lineW / 2
                y: face.height / 2 - face.outerR
                width: face.lineW
                height: face.lineLen
                radius: face.lineW / 2
                color: host.foregroundColor
                opacity: 0.75
                antialiasing: true
                transform: Rotation {
                    origin.x: face.lineW / 2
                    origin.y: face.outerR
                    angle: index * 30
                }
            }
        }

        // Hour & minute hands (GPU-rotated; single-alpha layer in glass mode)
        Item {
            id: handsLayer
            anchors.fill: parent
            z: 8
            opacity: host.isGlass ? 0.92 : 1.0
            layer.enabled: host.isGlass
            layer.smooth: true
            readonly property real stemEnd: face.r * 0.15
            readonly property real stemW: face.r * 0.0336
            readonly property real pillW: face.r * 0.065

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
                    width: handsLayer.stemW; height: handsLayer.stemEnd
                    color: host.foregroundColor; antialiasing: true
                }
                Rectangle {
                    x: parent.width / 2 - handsLayer.pillW / 2
                    y: parent.height / 2 - face.hourLen
                    width: handsLayer.pillW; height: Math.max(0, face.hourLen - handsLayer.stemEnd)
                    radius: handsLayer.pillW / 2
                    color: host.foregroundColor; antialiasing: true
                }
            }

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
                    width: handsLayer.stemW; height: handsLayer.stemEnd
                    color: host.foregroundColor; antialiasing: true
                }
                Rectangle {
                    x: parent.width / 2 - handsLayer.pillW / 2
                    y: parent.height / 2 - face.minuteLen
                    width: handsLayer.pillW; height: Math.max(0, face.minuteLen - handsLayer.stemEnd)
                    radius: handsLayer.pillW / 2
                    color: host.foregroundColor; antialiasing: true
                }
            }

            Rectangle {
                width: face.r * 0.100; height: width; radius: width / 2
                anchors.centerIn: parent
                color: host.foregroundColor; antialiasing: true
            }
        }

        // Second hand (GPU-rotated)
        Item {
            id: secondLayer
            anchors.fill: parent
            z: 10
            readonly property real len: face.outerR
            readonly property real counterWeight: face.r * 0.15
            readonly property real hw: face.r * 0.007 * 1.3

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

        // Center hinge dot
        Rectangle {
            z: 20
            width: face.r * 0.070; height: width; radius: width / 2
            anchors.centerIn: parent
            color: "#F6A029"; antialiasing: true
        }
    }
}
