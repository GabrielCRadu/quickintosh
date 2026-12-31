// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/city-2/contents/ui/main.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).

import QtQuick
import QtQuick.Layouts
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
    readonly property color cardLabelColor: (host.isSolidMode && host.opaqueBackground) ? "#ffffff" : host.foregroundColor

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

    readonly property bool _single: host.size === "s" || Math.min(host.width, host.height) < 120 || world.count <= 1
    readonly property bool _wide: !_single && host.width >= host.height * 1.6
    readonly property int _cols: _single ? 1 : (_wide ? Math.max(1, world.count) : 2)
    readonly property int _shownCount: _single ? 1 : Math.min(world.count, 4)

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

    // Single (1x1)
    Item {
        anchors.fill: parent
        visible: host._single
        readonly property var e: world.entries.length ? world.entries[0] : null
        readonly property real _r: Math.min(width, height) * 0.42
        readonly property real _annoFont: Math.max(7, _r * 0.16)
        readonly property real _annoInset: _r * 0.40
        readonly property real _annoOpacity: (host.isGlass ? 0.55 : 1.0) * 0.55

        LgCityDial {
            anchors.fill: parent
            anchors.margins: Math.min(host.width, host.height) * 0.08
            fontFamily: host.fontName
            hasUserFont: host.hasUserFont
            ringStyle: "hourLines"
            showSeconds: true
            thickSecond: true
            hourAngle: parent.e ? parent.e.hourAngle : 0
            minuteAngle: parent.e ? parent.e.minuteAngle : 0
            secondAngle: world.sweepAngle
            discVisible: true
            discColor: host.isGlass ? Qt.rgba(1, 1, 1, 0.10) : (host.realLight ? "#ffffff" : "#343436")
            markColor: host.foregroundColor
            tickMajorOpacity: 0.75
            handOpacity: host.isGlass ? 0.92 : 1.0
        }

        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height / 2 - parent._annoInset - height / 2
            text: parent.e ? parent.e.code : ""
            font.family: host.fontName; font.pixelSize: parent._annoFont
            font.weight: host.hasUserFont ? Font.Medium : Font.Normal
            font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 450 })
            color: host.foregroundColor; opacity: parent._annoOpacity
        }
        Text {
            anchors.horizontalCenter: parent.horizontalCenter
            y: parent.height / 2 + parent._annoInset - height / 2
            text: parent.e ? parent.e.offsetLabel.replace("HRS", "") : ""
            font.family: host.fontName; font.pixelSize: parent._annoFont
            font.weight: host.hasUserFont ? Font.Medium : Font.Normal
            font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 450 })
            color: host.foregroundColor; opacity: parent._annoOpacity
        }
    }

    // Grid (2x2) / Row (4x2)
    GridLayout {
        anchors.fill: parent
        anchors.margins: Math.round(Math.min(host.width, host.height) * 0.06)
        visible: !host._single
        columns: host._cols
        rowSpacing: Math.round(anchors.margins * 0.4)
        columnSpacing: Math.round(anchors.margins * 0.4)

        Repeater {
            model: host._single ? 0 : host._shownCount
            delegate: Item {
                id: cell
                required property int index
                readonly property var e: world.entries[index] || ({})
                Layout.fillWidth: true
                Layout.fillHeight: true

                readonly property real infoH: host._wide ? Math.round(height * 0.34) : 0
                readonly property real faceInset: host._wide ? Math.round(width * 0.08) : 10
                readonly property real faceSize: Math.max(0, Math.min(width - faceInset, height - infoH))
                readonly property bool isDay: e.isDay !== false

                Item {
                    width: cell.faceSize
                    height: cell.faceSize + (host._wide ? lbl.implicitHeight + Math.round(cell.faceSize * 0.04) : 0)
                    anchors.centerIn: parent

                    LgCityDial {
                        id: gFace
                        width: cell.faceSize; height: cell.faceSize
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.top: parent.top
                        fontFamily: host.fontName
                        hasUserFont: host.hasUserFont
                        ringStyle: "hourLines"
                        showSeconds: true
                        thickSecond: true
                        hourAngle: cell.e.hourAngle || 0
                        minuteAngle: cell.e.minuteAngle || 0
                        secondAngle: cell.e.secondAngle || 0
                        discVisible: true
                        discColor: cell.isDay ? "#ffffff" : "#343436"
                        markColor: cell.isDay ? "#1A1B1E" : "#ffffff"
                        tickMajorOpacity: 0.75
                        handOpacity: 0.92
                    }

                    Text {
                        anchors.horizontalCenter: gFace.horizontalCenter
                        y: gFace.y + cell.faceSize * 0.30 - height / 2
                        text: cell.e.code || ""
                        font.family: host.fontName
                        font.pixelSize: Math.max(6, cell.faceSize * 0.13)
                        font.weight: host.hasUserFont ? Font.Medium : Font.Normal
                        font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 450 })
                        color: cell.isDay ? "#1A1B1E" : "#ffffff"
                        opacity: (host.isGlass ? 0.55 : 1.0) * 0.55
                    }

                    Column {
                        id: lbl
                        visible: host._wide
                        anchors.top: gFace.bottom
                        anchors.topMargin: Math.round(cell.faceSize * 0.04)
                        width: parent.width
                        spacing: Math.round(Math.max(8, cell.faceSize * 0.13) * 0.15)
                        readonly property real bf: Math.max(8, cell.faceSize * 0.13)

                        Text {
                            width: parent.width; horizontalAlignment: Text.AlignHCenter; elide: Text.ElideRight
                            text: cell.e.label || ""
                            font.family: host.fontName; font.pixelSize: parent.bf
                            font.weight: host.hasUserFont ? Font.Medium : Font.Normal
                            font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 420 })
                            color: host.cardLabelColor
                        }
                        Text {
                            width: parent.width; horizontalAlignment: Text.AlignHCenter
                            text: cell.e.dayWord || ""
                            font.family: host.fontName; font.pixelSize: Math.max(7, Math.round(parent.bf * 0.85))
                            font.weight: host.hasUserFont ? Font.Medium : Font.Normal
                            font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 420 })
                            color: host.cardLabelColor; opacity: host.isGlass ? 0.85 : 0.6
                        }
                        Text {
                            width: parent.width; horizontalAlignment: Text.AlignHCenter
                            text: cell.e.offsetLabel || ""
                            font.family: host.fontName; font.pixelSize: Math.max(7, Math.round(parent.bf * 0.85))
                            font.weight: host.hasUserFont ? Font.Medium : Font.Normal
                            font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 420 })
                            color: host.cardLabelColor; opacity: host.isGlass ? 0.85 : 0.6
                        }
                    }
                }
            }
        }
    }
}
