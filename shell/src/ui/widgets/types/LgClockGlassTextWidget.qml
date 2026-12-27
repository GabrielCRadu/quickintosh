// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/clock-glass-text/contents/ui/main.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// Apple iOS glyph fonts replaced with bundled SIL OFL fonts (Rubik, Baloo 2, Poiret One,
// DM Serif Display, Bungee); user widgetFont overrides.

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
    readonly property color solidBgColor: host.realLight ? "#1A1B1E" : "#FFFFFF"

    FontLoader { id: fontRubik;   source: Qt.resolvedUrl("../../../assets/fonts/creative/rubik/Rubik[wght].ttf") }
    FontLoader { id: fontBaloo;   source: Qt.resolvedUrl("../../../assets/fonts/creative/baloo2/Baloo2[wght].ttf") }
    FontLoader { id: fontPoiret;  source: Qt.resolvedUrl("../../../assets/fonts/creative/poiretone/PoiretOne-Regular.ttf") }
    FontLoader { id: fontDMSerif; source: Qt.resolvedUrl("../../../assets/fonts/creative/dmserifdisplay/DMSerifDisplay-Regular.ttf") }
    FontLoader { id: fontBungee;  source: Qt.resolvedUrl("../../../assets/fonts/creative/bungee/Bungee-Regular.ttf") }

    readonly property bool hasUserFont: !!(host.widgetData?.widgetFont && host.widgetData.widgetFont.length > 0)
    readonly property var _glyphFonts: [fontRubik.name, fontBaloo.name, fontPoiret.name, fontDMSerif.name, fontBungee.name]
    readonly property int _glyphIdx: Math.max(0, Math.min(_glyphFonts.length - 1, host.widgetData?.lgGlyphFont ?? 0))
    readonly property string glyphFontName: hasUserFont ? host.widgetData.widgetFont : _glyphFonts[_glyphIdx]
    readonly property string dayFontName: hasUserFont ? host.widgetData.widgetFont : fontRubik.name
    readonly property int textTintPct: host.widgetData?.lgTextTintPct ?? 20
    readonly property color textColor: host.widgetData?.lgTextColor || "#ffffff"

    property date now: host.simulatedDate !== null ? host.simulatedDate : new Date()
    readonly property int hour12: ((now.getHours() + 11) % 12) + 1
    readonly property int minute: now.getMinutes()
    readonly property string dayName: Qt.formatDate(now, "d  dddd")

    onSimulatedDateChanged: { host.now = host.simulatedDate !== null ? host.simulatedDate : new Date(); textGlass.refreshMask() }
    onGlyphFontNameChanged: textGlass.refreshMask()
    onNowChanged: textGlass.refreshMask()

    Timer {
        interval: 1000
        repeat: true
        running: host.simulatedDate === null && !host.isSnapshot && host.visible
            && !(host.desktopWidget && typeof RenderingState !== "undefined" && (!!RenderingState.desktopHidden || !!RenderingState.covered))
        onTriggered: {
            const n = new Date()
            if (n.getMinutes() !== host.now.getMinutes()
                || n.getHours() !== host.now.getHours()
                || n.getDate() !== host.now.getDate()) {
                host.now = n
            }
        }
    }

    readonly property real _bigFont: Math.max(16, Math.min(host.width * 0.42, host.height * 0.62))
    readonly property real _avail: Math.max(40, host.width * 0.86)

    // Off-screen glyph mask (white on transparent)
    LgGlassClockText {
        id: glyphMask
        visible: false
        anchors.centerIn: parent
        width: host.width
        height: host.height
        fontFamily: host.glyphFontName
        dayFontFamily: host.dayFontName
        fontPixelSize: host._bigFont
        availableWidth: host._avail
        fontWeight: (!host.hasUserFont && host._glyphIdx === 0) ? Font.Normal : Font.DemiBold
        fontVariableAxes: (!host.hasUserFont && host._glyphIdx === 0) ? ({ "wght": 600 }) : ({})
        dayFontWeight: !host.hasUserFont ? Font.Normal : Font.DemiBold
        dayFontVariableAxes: !host.hasUserFont ? ({ "wght": 600 }) : ({})
        rowGapScale: !host.hasUserFont ? -0.05 : 0.04
        hour12: host.hour12
        minute: host.minute
        dayText: host.dayName
        glyphColor: "#ffffff"
        glyphOpacity: 1.0
    }

    LgTextGlass {
        id: textGlass
        anchors.fill: parent
        widgetConfig: host.widgetData
        maskSource: glyphMask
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

    LgGlassClockText {
        visible: host.isGlass && host.textTintPct > 0
        anchors.centerIn: parent
        width: host.width
        height: host.height
        fontFamily: host.glyphFontName
        dayFontFamily: host.dayFontName
        fontPixelSize: host._bigFont
        availableWidth: host._avail
        fontWeight: (!host.hasUserFont && host._glyphIdx === 0) ? Font.Normal : Font.DemiBold
        fontVariableAxes: (!host.hasUserFont && host._glyphIdx === 0) ? ({ "wght": 600 }) : ({})
        dayFontWeight: !host.hasUserFont ? Font.Normal : Font.DemiBold
        dayFontVariableAxes: !host.hasUserFont ? ({ "wght": 600 }) : ({})
        rowGapScale: !host.hasUserFont ? -0.05 : 0.04
        hour12: host.hour12
        minute: host.minute
        dayText: host.dayName
        glyphColor: host.textColor
        glyphOpacity: host.textTintPct / 100
    }
}
