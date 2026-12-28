// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/timer/contents/ui/main.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// Bound to shared TimerState so island and widget stay in sync. Uses notch SVG icons
// (no Apple assets) and bundled SIL OFL DM Sans with tabular numerals.

import QtQuick
import QtQuick.Layouts
import QtQuick.Effects
import Quickshell
import qs.services

WidgetBase {
    id: host
    fullBleed: true

    property Item backdropSource: null
    property Item backdropRoot: null
    property bool mirrorBackdropY: true
    property string shaderDirOverride: ""

    readonly property string themeStyle: host.look ? host.look.theme : "glass"
    readonly property bool isGlass: host.look ? host.look.glass : true
    readonly property bool isSolidMode: themeStyle === "light" || themeStyle === "dark"
    readonly property bool isLight: host.look ? host.look.light : false
    readonly property color glassTint: (host.isGlass && host.isLight) ? "#ffffff" : "#000000"
    readonly property color fgColor: host.isLight ? "#1A1B1E" : "#ffffff"
    readonly property color solidBgColor: host.isLight ? "#ffffff" : "#1A1B1E"
    readonly property color countdownColor: (host.isGlass && !host.isLight) ? "#ffffff" : "#FF8B00"
    readonly property color actionGreenBg: host.isGlass ? "#00A832" : Qt.rgba(0, 0.659, 0.196, 0.18)
    readonly property color actionOrangeBg: host.isGlass ? "#FF8E00" : Qt.rgba(1, 0.557, 0, 0.18)
    readonly property color cancelBg: host.isGlass
        ? (host.isLight ? Qt.rgba(0, 0, 0, 0.12) : Qt.rgba(1, 1, 1, 0.25))
        : Qt.rgba(host.fgColor.r, host.fgColor.g, host.fgColor.b, 0.12)
    readonly property bool _cardLight: host.isLight
    readonly property color cardBg: host._cardLight ? "#000000" : "#ffffff"
    readonly property real cardBgOpacity: host._cardLight ? 0.08 : 0.10
    readonly property real cardHoverOpacity: host._cardLight ? 0.14 : 0.17
    readonly property real cardPressOpacity: host._cardLight ? 0.20 : 0.22
    readonly property bool _desktopPaused: host.desktopWidget
        && typeof RenderingState !== "undefined"
        && (!!RenderingState.desktopHidden || !!RenderingState.covered)
    readonly property bool reduceMotion: SettingsPreferences.accessibility.reduceMotion || host._desktopPaused

    FontLoader {
        id: dmSans
        source: Qt.resolvedUrl("../../../assets/fonts/creative/dmsans/DMSans[opsz,wght].ttf")
    }
    readonly property bool hasUserFont: !!(host.widgetData?.widgetFont && host.widgetData.widgetFont.length > 0)
    readonly property string fontName: hasUserFont ? host.widgetData.widgetFont : dmSans.name

    // Shared TimerState bindings (0=IDLE, 1=RUNNING, 2=PAUSED, 3=FINISHED)
    readonly property bool hasTimerSvc: typeof TimerState !== "undefined"
    readonly property int timerPhase: !hasTimerSvc ? 0
        : TimerState.firing ? 3
        : TimerState.running ? 1
        : (TimerState.totalMs > 0 && TimerState.remainingAtPauseMs > 0) ? 2 : 0
    readonly property double remMs: !hasTimerSvc ? 0 : TimerState.remainingMs
    readonly property int displayMin: Math.floor(Math.ceil(remMs / 1000) / 60)
    readonly property int displaySec: Math.ceil(remMs / 1000) % 60

    property int selectedMinutes: 5
    property int selectedSeconds: 0

    readonly property var presets: [
        { label: I18n.tr("%1 min").arg(1),  mins: 1 },
        { label: I18n.tr("%1 min").arg(2),  mins: 2 },
        { label: I18n.tr("%1 min").arg(3),  mins: 3 },
        { label: I18n.tr("%1 min").arg(5),  mins: 5 },
        { label: I18n.tr("%1 min").arg(10), mins: 10 },
        { label: I18n.tr("%1 min").arg(15), mins: 15 }
    ]

    readonly property bool isWide: host.width >= host.height * 1.65
    readonly property real minSide: Math.min(host.width, host.height)
    readonly property real btnSize: Math.max(28, minSide * 0.22)
    readonly property real wideGap: Math.round(host.height * 0.04)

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

    component TintedSvg: Item {
        property url source: ""
        property color color: host.fgColor
        Image {
            id: raw; anchors.fill: parent; source: parent.source
            fillMode: Image.PreserveAspectFit; smooth: true; visible: false
            sourceSize: Qt.size(Math.max(16, width * 2), Math.max(16, height * 2))
        }
        MultiEffect { anchors.fill: parent; source: raw; colorization: 1.0; colorizationColor: parent.color }
    }

    // Visual rolling digit matching reference RollingDigit.qml (520ms OutCubic + damped spring + scale)
    component RollDigit: Item {
        id: rd
        property string digit: "0"
        property real fontSize: 64
        property color color: host.countdownColor
        property int duration: 520
        property real springAmplitude: 0.12
        clip: true
        width: rd.fontSize * 0.72
        height: rd.fontSize * 1.7

        FontMetrics {
            id: fm
            font.family: host.fontName
            font.pixelSize: Math.max(8, rd.fontSize)
            font.weight: host.hasUserFont ? Font.Thin : Font.Normal
            font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 200 })
        }
        readonly property real _glyphH: fm.ascent + fm.descent
        readonly property real _springOffset: -Math.exp(-5.2 * rd._springT) * Math.cos(7.6 * rd._springT) * rd._glyphH * rd.springAmplitude
        property string _rest: digit
        property string _from: digit
        property string _to: digit
        property bool _rolling: false
        property real _p: 1
        property real _springT: 0
        property real _inScale: 1
        property real _outScale: 1

        onDigitChanged: {
            if (digit === _rest && !_rolling) return
            if (host.reduceMotion) { _rest = digit; _rolling = false; return }
            _from = _rolling ? _to : _rest
            _to = digit
            _p = 0; _springT = 0; _rolling = true
            rollAnim.restart()
        }

        SequentialAnimation {
            id: rollAnim
            ParallelAnimation {
                NumberAnimation { target: rd; property: "_p"; from: 0; to: 1; duration: rd.duration; easing.type: Easing.OutCubic }
                NumberAnimation { target: rd; property: "_springT"; from: 0; to: 1; duration: Math.round(rd.duration * 1.25); easing.type: Easing.Linear }
                NumberAnimation { target: rd; property: "_inScale"; from: 0.0; to: 1.0; duration: rd.duration; easing.type: Easing.OutQuint }
                NumberAnimation { target: rd; property: "_outScale"; from: 1.0; to: 0.0; duration: rd.duration; easing.type: Easing.OutQuint }
            }
            onFinished: {
                rd._rest = rd._to; rd._p = 1; rd._springT = 0; rd._inScale = 1; rd._outScale = 1; rd._rolling = false
            }
        }

        Text {
            anchors.centerIn: parent; visible: !rd._rolling
            text: rd._rest; color: rd.color
            font.family: host.fontName; font.pixelSize: rd.fontSize
            font.weight: host.hasUserFont ? Font.Thin : Font.Normal
            font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 200 })
            font.features: ({ "tnum": 1 })
        }
        Text {
            width: rd.width; height: rd._glyphH; x: 0; y: (rd.height - height) / 2 + rd._springOffset
            visible: rd._rolling; text: rd._from; color: rd.color
            opacity: 1 - Math.max(0, Math.min(1, (rd._p - 0.55) / 0.40))
            font.family: host.fontName; font.pixelSize: rd.fontSize
            font.weight: host.hasUserFont ? Font.Thin : Font.Normal
            font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 200 })
            font.features: ({ "tnum": 1 })
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            transform: Scale { origin.x: rd.width / 2; origin.y: rd._glyphH; xScale: rd._outScale; yScale: rd._outScale }
        }
        Text {
            width: rd.width; height: rd._glyphH; x: 0; y: (rd.height - height) / 2 + rd._springOffset
            visible: rd._rolling; text: rd._to; color: rd.color
            opacity: Math.max(0, Math.min(1, rd._p / 0.30))
            font.family: host.fontName; font.pixelSize: rd.fontSize
            font.weight: host.hasUserFont ? Font.Thin : Font.Normal
            font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 200 })
            font.features: ({ "tnum": 1 })
            horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
            transform: Scale { origin.x: rd.width / 2; origin.y: 0; xScale: rd._inScale; yScale: rd._inScale }
        }
    }

    // Left panel: Vertical Presets list (matches reference PresetCard.qml)
    Item {
        id: leftPanel
        visible: host.isWide
        clip: true
        anchors { top: parent.top; left: parent.left; bottom: parent.bottom; right: rightPanel.left; rightMargin: host.wideGap }
        readonly property real marginPx: Math.round(host.height * 0.09)
        readonly property real cardSize: Math.max(10, Math.round(host.height * 0.052))
        readonly property real cardSpacing: Math.round(host.height * 0.025)

        Text {
            id: pTitle
            anchors { top: parent.top; left: parent.left; topMargin: leftPanel.marginPx; leftMargin: leftPanel.marginPx }
            text: I18n.tr("Presets"); color: host.fgColor; opacity: 0.55
            font.family: host.fontName; font.pixelSize: Math.max(10, Math.round(host.height * 0.058))
            font.letterSpacing: 0.5
        }
        ListView {
            anchors {
                top: pTitle.bottom; topMargin: leftPanel.cardSpacing
                left: parent.left; right: parent.right; bottom: parent.bottom
                leftMargin: leftPanel.marginPx; rightMargin: leftPanel.marginPx; bottomMargin: leftPanel.marginPx
            }
            model: host.presets
            spacing: leftPanel.cardSpacing
            clip: true
            delegate: Item {
                id: pCard
                required property var modelData
                width: ListView.view.width
                height: Math.round(leftPanel.cardSize * 2.8)
                readonly property real pad: Math.round(height * 0.22)
                opacity: host.timerPhase === 0 ? 1.0 : 0.35
                Behavior on opacity { NumberAnimation { duration: 150 } }

                Rectangle {
                    anchors.fill: parent
                    radius: Math.round(pCard.height * 0.25)
                    color: host.cardBg
                    opacity: pMouse.pressed ? host.cardPressOpacity
                        : (pMouse.containsMouse ? host.cardHoverOpacity : host.cardBgOpacity)
                    Behavior on opacity { NumberAnimation { duration: 100 } }
                }
                Text {
                    anchors { left: parent.left; leftMargin: pCard.pad + 9; verticalCenter: parent.verticalCenter }
                    text: pCard.modelData.label
                    color: host.fgColor
                    font.family: host.fontName; font.pixelSize: leftPanel.cardSize
                    font.weight: Font.Normal
                    font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 400 })
                }
                MouseArea {
                    id: pMouse; anchors.fill: parent; enabled: host.timerPhase === 0; hoverEnabled: true
                    cursorShape: host.timerPhase === 0 ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: {
                        minPicker.setIndex(pCard.modelData.mins)
                        secPicker.setIndex(0)
                        host.selectedMinutes = pCard.modelData.mins; host.selectedSeconds = 0
                        if (host.hasTimerSvc) TimerState.start(pCard.modelData.mins * 60 * 1000)
                    }
                }
            }
        }
    }

    // Right panel: Picker / Countdown + Buttons
    Item {
        id: rightPanel
        width: host.isWide ? host.height : host.width
        anchors { top: parent.top; right: parent.right; bottom: parent.bottom }

        // IDLE inertia cylinder pickers
        Item {
            id: pickerArea
            anchors { top: parent.top; left: parent.left; right: parent.right; bottom: btnRow.top }
            visible: host.timerPhase === 0
            opacity: host.timerPhase === 0 ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 180 } }

            Row {
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: -secPicker.labelRoom / 2
                spacing: Math.max(host.minSide * 0.12, minPicker.labelRoom + 2)

                LgCylinderPicker {
                    id: minPicker
                    count: 100; label: I18n.tr("min")
                    fontFamily: host.fontName; labelFontFamily: host.fontName
                    textColor: host.fgColor; separatorColor: host.fgColor
                    fontWeight: host.hasUserFont ? Font.Medium : Font.Normal
                    fontSizeScale: 0.82
                    height: Math.max(90, pickerArea.height * 0.86)
                    width: Math.max(42, host.minSide * 0.22)
                    Component.onCompleted: setIndex(host.selectedMinutes)
                    onCurrentIndexChanged: host.selectedMinutes = currentIndex
                }

                LgCylinderPicker {
                    id: secPicker
                    count: 60; label: I18n.tr("sec")
                    fontFamily: host.fontName; labelFontFamily: host.fontName
                    textColor: host.fgColor; separatorColor: host.fgColor
                    fontWeight: host.hasUserFont ? Font.Medium : Font.Normal
                    fontSizeScale: 0.82
                    height: Math.max(90, pickerArea.height * 0.86)
                    width: Math.max(42, host.minSide * 0.22)
                    Component.onCompleted: setIndex(host.selectedSeconds)
                    onCurrentIndexChanged: host.selectedSeconds = currentIndex
                }
            }
        }

        // Active countdown (matches reference CountdownDisplay.qml proportions)
        Item {
            id: countdownArea
            anchors { top: parent.top; left: parent.left; right: parent.right; bottom: btnRow.top }
            visible: host.timerPhase !== 0
            opacity: host.timerPhase !== 0 ? 1.0 : 0.0
            Behavior on opacity { NumberAnimation { duration: 180 } }

            Item {
                anchors.centerIn: parent
                width: parent.width * 0.92
                height: parent.height * 0.75
                readonly property real df: Math.min(width, height) * 0.48
                readonly property real gap: df * 0.02
                readonly property real colonW: df * 0.28
                readonly property real dotSize: df * 0.08
                readonly property string mStr: String(host.displayMin).padStart(2, "0")
                readonly property string sStr: String(host.displaySec).padStart(2, "0")

                SequentialAnimation on opacity {
                    running: host.timerPhase === 3
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.3; duration: 500; easing.type: Easing.InOutQuad }
                    NumberAnimation { to: 1.0; duration: 500; easing.type: Easing.InOutQuad }
                    onRunningChanged: if (!running) parent.opacity = 1.0
                }

                Row {
                    anchors.centerIn: parent
                    spacing: parent.gap
                    RollDigit { digit: parent.parent.mStr[0]; fontSize: parent.parent.df; color: host.countdownColor }
                    RollDigit { digit: parent.parent.mStr[1]; fontSize: parent.parent.df; color: host.countdownColor }
                    Item {
                        width: parent.parent.colonW; height: parent.parent.df * 1.7
                        readonly property real ds: parent.parent.dotSize
                        readonly property real dsp: ds * 1.6
                        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: parent.height / 2 - parent.dsp / 2 - height; width: parent.ds; height: parent.ds; radius: parent.ds / 2; color: host.countdownColor; opacity: 0.8 }
                        Rectangle { anchors.horizontalCenter: parent.horizontalCenter; y: parent.height / 2 + parent.dsp / 2; width: parent.ds; height: parent.ds; radius: parent.ds / 2; color: host.countdownColor; opacity: 0.8 }
                    }
                    RollDigit { digit: parent.parent.sStr[0]; fontSize: parent.parent.df; color: host.countdownColor }
                    RollDigit { digit: parent.parent.sStr[1]; fontSize: parent.parent.df; color: host.countdownColor }
                }
            }
        }

        // Buttons row
        Item {
            id: btnRow
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: Math.round(host.minSide * 0.08) }
            height: host.btnSize

            Rectangle {
                visible: host.timerPhase !== 0
                opacity: host.timerPhase !== 0 ? 1.0 : 0.0
                Behavior on opacity { NumberAnimation { duration: 160 } }
                width: host.btnSize; height: width; radius: width / 2
                color: host.cancelBg
                x: parent.width / 4 - width / 2
                TintedSvg {
                    anchors.centerIn: parent; width: parent.width * 0.42; height: width
                    source: Qt.resolvedUrl("../../../assets/icons/notch/x.svg"); color: host.fgColor
                }
                MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: if (host.hasTimerSvc) TimerState.cancel() }
            }

            Rectangle {
                width: host.btnSize; height: width; radius: width / 2
                color: host.timerPhase === 1 ? host.actionOrangeBg : host.actionGreenBg
                x: host.timerPhase === 0 ? (parent.width - width) / 2 : (parent.width * 3 / 4 - width / 2)
                Behavior on x { NumberAnimation { duration: 220; easing.type: Easing.OutCubic } }
                opacity: (host.timerPhase !== 0 || host.selectedMinutes > 0 || host.selectedSeconds > 0) ? 1.0 : 0.35
                Behavior on opacity { NumberAnimation { duration: 150 } }
                TintedSvg {
                    anchors.centerIn: parent; width: parent.width * 0.42; height: width
                    source: Qt.resolvedUrl("../../../assets/icons/notch/" + (host.timerPhase === 1 ? "pause" : host.timerPhase === 3 ? "rotate-ccw" : "play") + ".svg")
                    color: host.isGlass ? "#ffffff" : (host.timerPhase === 1 ? "#FF8E00" : "#00A832")
                }
                MouseArea {
                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                    enabled: host.hasTimerSvc && (host.timerPhase !== 0 || host.selectedMinutes > 0 || host.selectedSeconds > 0)
                    onClicked: {
                        if (host.timerPhase === 0) TimerState.start((host.selectedMinutes * 60 + host.selectedSeconds) * 1000)
                        else if (host.timerPhase === 1) TimerState.pause()
                        else if (host.timerPhase === 2) TimerState.resume()
                        else TimerState.dismissFiring()
                    }
                }
            }
        }
    }
}
