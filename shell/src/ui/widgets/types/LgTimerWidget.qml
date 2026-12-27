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
    readonly property color fgColor: (host.isGlass && host.isLight) ? "#1A1B1E" : "#ffffff"
    readonly property color solidBgColor: host.isLight ? "#ffffff" : "#1A1B1E"
    readonly property color countdownColor: (host.isGlass && !host.isLight) ? "#ffffff" : "#FF8B00"
    readonly property color actionGreenBg: host.isGlass ? "#00A832" : Qt.rgba(0, 0.659, 0.196, 0.18)
    readonly property color actionOrangeBg: host.isGlass ? "#FF8E00" : Qt.rgba(1, 0.557, 0, 0.18)
    readonly property color cancelBg: host.isGlass
        ? (host.isLight ? Qt.rgba(0, 0, 0, 0.12) : Qt.rgba(1, 1, 1, 0.25))
        : Qt.rgba(host.fgColor.r, host.fgColor.g, host.fgColor.b, 0.12)
    readonly property color cardBg: (host.isGlass && host.isLight) || (!host.isGlass && host.isLight)
        ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, 0.10)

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
        { label: "1 min",  mins: 1,  pillColor: "#4ECDC4" },
        { label: "2 min",  mins: 2,  pillColor: "#45B7D1" },
        { label: "3 min",  mins: 3,  pillColor: "#96CEB4" },
        { label: "5 min",  mins: 5,  pillColor: "#FF6B6B" },
        { label: "10 min", mins: 10, pillColor: "#DDA0DD" },
        { label: "15 min", mins: 15, pillColor: "#FFB347" }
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

    // Visual 1 s rolling digit strip (does not alter shared TimerState)
    component RollDigit: Item {
        id: rd
        property string digit: "0"
        property real fontSize: 32
        property color color: host.countdownColor
        clip: true
        width: digitMetrics.width + 2
        height: rd.fontSize * 1.15
        TextMetrics {
            id: digitMetrics
            font.family: host.fontName
            font.pixelSize: Math.max(8, rd.fontSize)
            font.features: ({ "tnum": 1 })
            text: "8"
        }
        property string _cur: digit
        property string _prev: digit
        property real _offset: 0
        onDigitChanged: {
            if (digit === _cur) return
            _prev = _cur; _cur = digit
            _offset = 1
            rollAnim.restart()
        }
        NumberAnimation {
            id: rollAnim; target: rd; property: "_offset"
            from: 1; to: 0; duration: SettingsPreferences.accessibility.reduceMotion ? 0 : 280
            easing.type: Easing.OutCubic
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: -rd.height * (1 - rd._offset)
            text: rd._prev; color: rd.color; opacity: rd._offset
            font.family: host.fontName; font.pixelSize: rd.fontSize
            font.features: ({ "tnum": 1 })
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: rd.height * rd._offset
            text: rd._cur; color: rd.color; opacity: 1 - rd._offset * 0.2
            font.family: host.fontName; font.pixelSize: rd.fontSize
            font.features: ({ "tnum": 1 })
        }
    }

    // Left panel: Presets (wide mode)
    Item {
        id: leftPanel
        visible: host.isWide
        anchors { top: parent.top; left: parent.left; bottom: parent.bottom; right: rightPanel.left; rightMargin: host.wideGap }
        readonly property real marginPx: Math.round(host.height * 0.09)
        readonly property real cardSize: Math.max(9, Math.round(host.height * 0.052))

        Text {
            id: pTitle
            anchors { top: parent.top; left: parent.left; topMargin: leftPanel.marginPx; leftMargin: leftPanel.marginPx }
            text: I18n.tr("Presets"); color: host.fgColor; opacity: 0.55
            font.family: host.fontName; font.pixelSize: Math.max(10, Math.round(host.height * 0.058))
        }
        GridLayout {
            anchors { top: pTitle.bottom; topMargin: 8; left: parent.left; right: parent.right; bottom: parent.bottom; leftMargin: leftPanel.marginPx; rightMargin: leftPanel.marginPx; bottomMargin: leftPanel.marginPx }
            columns: 2; rowSpacing: 6; columnSpacing: 6
            Repeater {
                model: host.presets
                delegate: Rectangle {
                    required property var modelData
                    Layout.fillWidth: true; Layout.fillHeight: true
                    radius: 8; color: pMouse.pressed ? Qt.rgba(host.fgColor.r, host.fgColor.g, host.fgColor.b, 0.20) : host.cardBg
                    Row {
                        anchors.centerIn: parent; spacing: 6
                        Rectangle { width: 6; height: 14; radius: 3; anchors.verticalCenter: parent.verticalCenter; color: modelData.pillColor }
                        Text { text: modelData.label; color: host.fgColor; font.family: host.fontName; font.pixelSize: leftPanel.cardSize; font.weight: host.hasUserFont ? Font.Medium : Font.Normal; font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 500 }) }
                    }
                    MouseArea {
                        id: pMouse; anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                        onClicked: {
                            host.selectedMinutes = modelData.mins; host.selectedSeconds = 0
                            if (host.hasTimerSvc) TimerState.start(modelData.mins * 60 * 1000)
                        }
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

        // IDLE picker
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.top: parent.top
            anchors.bottom: btnRow.top
            anchors.topMargin: Math.round(host.minSide * 0.12)
            spacing: Math.round(host.minSide * 0.08)
            visible: host.timerPhase === 0

            Column {
                anchors.verticalCenter: parent.verticalCenter; spacing: 2
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: String(host.selectedMinutes).padStart(2, "0")
                    color: host.fgColor; font.family: host.fontName
                    font.pixelSize: Math.max(18, Math.round(host.minSide * 0.22))
                    font.features: ({ "tnum": 1 })
                }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "min"; color: host.fgColor; opacity: 0.55; font.family: host.fontName; font.pixelSize: Math.max(9, Math.round(host.minSide * 0.075)) }
                MouseArea {
                    width: Math.max(36, host.minSide * 0.24); height: 22
                    cursorShape: Qt.PointingHandCursor
                    onWheel: (w) => { host.selectedMinutes = Math.max(0, Math.min(99, host.selectedMinutes + (w.angleDelta.y > 0 ? 1 : -1))) }
                    onClicked: host.selectedMinutes = (host.selectedMinutes + 1) % 100
                }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                anchors.verticalCenterOffset: -Math.round(host.minSide * 0.06)
                text: ":"; color: host.fgColor; opacity: 0.45
                font.family: host.fontName; font.pixelSize: Math.max(18, Math.round(host.minSide * 0.20))
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter; spacing: 2
                Text {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: String(host.selectedSeconds).padStart(2, "0")
                    color: host.fgColor; font.family: host.fontName
                    font.pixelSize: Math.max(18, Math.round(host.minSide * 0.22))
                    font.features: ({ "tnum": 1 })
                }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: "sec"; color: host.fgColor; opacity: 0.55; font.family: host.fontName; font.pixelSize: Math.max(9, Math.round(host.minSide * 0.075)) }
                MouseArea {
                    width: Math.max(36, host.minSide * 0.24); height: 22
                    cursorShape: Qt.PointingHandCursor
                    onWheel: (w) => { host.selectedSeconds = Math.max(0, Math.min(59, host.selectedSeconds + (w.angleDelta.y > 0 ? 5 : -5))) }
                    onClicked: host.selectedSeconds = (host.selectedSeconds + 5) % 60
                }
            }
        }

        // Active countdown
        Row {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -host.btnSize * 0.5
            visible: host.timerPhase !== 0
            spacing: 2
            readonly property real df: Math.max(20, Math.round(host.minSide * 0.24))
            readonly property string mStr: String(host.displayMin).padStart(2, "0")
            readonly property string sStr: String(host.displaySec).padStart(2, "0")

            SequentialAnimation on opacity {
                running: host.timerPhase === 3
                loops: Animation.Infinite
                NumberAnimation { to: 0.3; duration: 500; easing.type: Easing.InOutQuad }
                NumberAnimation { to: 1.0; duration: 500; easing.type: Easing.InOutQuad }
                onRunningChanged: if (!running) parent.opacity = 1.0
            }

            RollDigit { digit: parent.mStr[0]; fontSize: parent.df; color: host.countdownColor }
            RollDigit { digit: parent.mStr[1]; fontSize: parent.df; color: host.countdownColor }
            Text { text: ":"; color: host.countdownColor; font.family: host.fontName; font.pixelSize: parent.df; anchors.verticalCenter: parent.verticalCenter }
            RollDigit { digit: parent.sStr[0]; fontSize: parent.df; color: host.countdownColor }
            RollDigit { digit: parent.sStr[1]; fontSize: parent.df; color: host.countdownColor }
        }

        // Buttons row
        Item {
            id: btnRow
            anchors { left: parent.left; right: parent.right; bottom: parent.bottom; bottomMargin: Math.round(host.minSide * 0.08) }
            height: host.btnSize

            Rectangle {
                visible: host.timerPhase !== 0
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
                Behavior on x { NumberAnimation { duration: 200; easing.type: Easing.OutCubic } }
                opacity: (host.timerPhase !== 0 || host.selectedMinutes > 0 || host.selectedSeconds > 0) ? 1.0 : 0.35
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
