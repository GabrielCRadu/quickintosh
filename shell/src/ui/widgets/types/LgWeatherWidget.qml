// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/weather/contents/ui/main.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// Adapted for Quickshell / Quickintosh using WeatherState, existing notch SVG icons
// (no Apple weather assets), and bundled SIL OFL DM Sans.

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

    FontLoader {
        id: dmSans
        source: Qt.resolvedUrl("../../../assets/fonts/creative/dmsans/DMSans[opsz,wght].ttf")
    }
    readonly property bool hasUserFont: !!(host.widgetData?.widgetFont && host.widgetData.widgetFont.length > 0)
    readonly property string fontName: hasUserFont ? host.widgetData.widgetFont : dmSans.name

    // WeatherState bindings
    readonly property bool useF: !!host.widgetData?.weatherFahrenheit
    function fmtTemp(c) {
        if (!Number.isFinite(c)) return "--"
        return String(Math.round(host.useF ? (c * 9 / 5 + 32) : c))
    }

    readonly property string cityName: host.widgetData?.weatherLocation === false
        ? ""
        : ((typeof WeatherState !== "undefined" && WeatherState.city) ? WeatherState.city : I18n.tr("Weather"))
    readonly property bool ready: typeof WeatherState !== "undefined" && WeatherState.available
    readonly property string curTemp: ready ? fmtTemp(WeatherState.tempC) : "--"
    readonly property string condition: (typeof WeatherState !== "undefined" && WeatherState.description) ? WeatherState.description : I18n.tr("Loading…")
    readonly property string windText: ready ? (Math.round(WeatherState.windSpeed) + " km/h") : "--"
    readonly property int wCode: ready ? WeatherState.weatherCode : 0
    readonly property bool isNight: ready ? !WeatherState.isDay : false

    readonly property var dailyList: (typeof WeatherState !== "undefined" && WeatherState.forecast) ? WeatherState.forecast : []
    readonly property var hourlyList: (typeof WeatherState !== "undefined" && WeatherState.hourly) ? WeatherState.hourly : []
    readonly property string highTemp: dailyList.length > 0 ? fmtTemp(dailyList[0].hi ?? dailyList[0].high ?? WeatherState.tempC) : curTemp
    readonly property string lowTemp: dailyList.length > 0 ? fmtTemp(dailyList[0].lo ?? dailyList[0].low ?? WeatherState.tempC) : curTemp

    readonly property string gradCat: {
        const c = host.wCode
        if (c >= 95) return "storm"
        if ((c >= 71 && c <= 77) || c === 85 || c === 86) return "snow"
        if ((c >= 51 && c <= 67) || (c >= 80 && c <= 82)) return "rain"
        if (c === 45 || c === 48) return "fog"
        if (c === 2 || c === 3) return host.isNight ? "nightcloudy" : "cloudy"
        return host.isNight ? "nightclear" : "clear"
    }
    readonly property color gradTop: ({
        clear: "#5188BD", cloudy: "#8E9EAF", rain: "#607B8A", storm: "#3A3A4A",
        snow: "#B0C4DE", fog: "#9CA3AF", nightclear: "#1A1A3E", nightcloudy: "#2C3040"
    })[gradCat] || "#5188BD"
    readonly property color gradBottom: ({
        clear: "#194E84", cloudy: "#4A5568", rain: "#2C3E50", storm: "#1A1A2E",
        snow: "#708090", fog: "#6B7280", nightclear: "#0D0D2B", nightcloudy: "#1A1E2A"
    })[gradCat] || "#194E84"

    function iconPathForCode(code) {
        if (code >= 95) return Qt.resolvedUrl("../../../assets/icons/notch/cloud-lightning.svg")
        if ((code >= 71 && code <= 77) || code === 85 || code === 86) return Qt.resolvedUrl("../../../assets/icons/notch/cloud-snow.svg")
        if (code >= 51 && code <= 57) return Qt.resolvedUrl("../../../assets/icons/notch/cloud-drizzle.svg")
        if ((code >= 61 && code <= 67) || (code >= 80 && code <= 82)) return Qt.resolvedUrl("../../../assets/icons/notch/cloud-rain.svg")
        if (code === 1 || code === 2 || code === 3 || code === 45 || code === 48) return Qt.resolvedUrl("../../../assets/icons/notch/cloud.svg")
        return Qt.resolvedUrl("../../../assets/icons/notch/sun.svg")
    }

    readonly property bool isWide: host.width >= host.height * 1.8
    readonly property real labelSize: Math.max(9, Math.round(Math.min(host.height, 350) * 0.065))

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
        solidColor: host.gradTop
        solidColorBottom: host.gradBottom
    }

    component TintedIcon: Item {
        property url source: ""
        property color color: host.fgColor
        Image {
            id: rawImg; anchors.fill: parent; source: parent.source
            fillMode: Image.PreserveAspectFit; smooth: true; visible: false
            sourceSize: Qt.size(Math.max(16, width * 2), Math.max(16, height * 2))
        }
        MultiEffect {
            anchors.fill: parent; source: rawImg
            colorization: 1.0; colorizationColor: parent.color
        }
    }

    // ── Small Layout ─────────────────────────────────────────────
    Item {
        visible: !host.isWide
        anchors.fill: parent
        anchors.margins: Math.round(host.height * 0.09)

        Row {
            id: smCity; anchors.top: parent.top; anchors.left: parent.left; spacing: Math.max(3, Math.round(host.labelSize * 0.3))
            Text {
                text: host.cityName; color: host.fgColor
                font.family: host.fontName; font.pixelSize: Math.round(host.labelSize * 1.1)
                font.weight: host.hasUserFont ? Font.Medium : Font.Normal
                font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 500 })
            }
            TintedIcon {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(8, Math.round(host.labelSize * 0.85)); height: width
                source: Qt.resolvedUrl("../../../assets/icons/notch/navigation.svg")
                color: host.fgColor
            }
        }

        Text {
            anchors.top: smCity.bottom; anchors.left: parent.left
            text: host.curTemp + "°"; color: host.fgColor
            font.family: host.fontName; font.pixelSize: Math.round(host.labelSize * 3.8)
            font.weight: host.hasUserFont ? Font.Thin : Font.Normal
            font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 250 })
        }

        TintedIcon {
            id: smIcon; anchors.top: parent.top; anchors.right: parent.right
            width: Math.round(host.labelSize * 2.8); height: width
            source: host.iconPathForCode(host.wCode); color: host.fgColor
        }

        Column {
            anchors.top: smIcon.bottom; anchors.topMargin: Math.round(host.labelSize * 0.25); anchors.right: parent.right
            spacing: 1
            Text { anchors.right: parent.right; text: "↑ " + host.highTemp + "°"; color: host.fgColor; font.family: host.fontName; font.pixelSize: host.labelSize }
            Text { anchors.right: parent.right; text: "↓ " + host.lowTemp + "°"; color: host.fgColor; opacity: 0.7; font.family: host.fontName; font.pixelSize: host.labelSize }
        }

        Column {
            anchors.left: parent.left; anchors.bottom: parent.bottom; spacing: 0
            readonly property real _infoSize: Math.round(host.labelSize * 0.88)
            Text { text: host.condition; color: host.fgColor; font.family: host.fontName; font.pixelSize: parent._infoSize; font.weight: host.hasUserFont ? Font.Medium : Font.Normal; font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 500 }) }
            Item { width: 1; height: Math.round(host.labelSize * 0.35) }
            Text { text: I18n.tr("Wind"); color: host.fgColor; font.family: host.fontName; font.pixelSize: parent._infoSize; font.weight: host.hasUserFont ? Font.Medium : Font.Normal; font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 500 }) }
            Text { text: host.windText; color: host.fgColor; opacity: 0.55; font.family: host.fontName; font.pixelSize: parent._infoSize }
        }
    }

    // ── Medium (Wide) Layout ─────────────────────────────────────
    Column {
        visible: host.isWide
        anchors.fill: parent; anchors.margins: Math.round(host.height * 0.09); spacing: 0

        Item {
            id: wideTop; width: parent.width; height: parent.height * 0.50
            Column {
                anchors.left: parent.left; anchors.top: parent.top; spacing: 0
                Text { text: host.cityName; color: host.fgColor; font.family: host.fontName; font.pixelSize: Math.round(host.labelSize * 1.15); font.weight: host.hasUserFont ? Font.Medium : Font.Normal; font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 500 }) }
                Text { text: host.curTemp + "°"; color: host.fgColor; font.family: host.fontName; font.pixelSize: Math.round(host.labelSize * 3.4); font.weight: host.hasUserFont ? Font.Thin : Font.Normal; font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 250 }) }
            }
            Column {
                anchors.right: parent.right; anchors.top: parent.top; spacing: Math.round(host.labelSize * 0.2)
                TintedIcon { anchors.right: parent.right; width: Math.round(host.labelSize * 2.8); height: width; source: host.iconPathForCode(host.wCode); color: host.fgColor }
                Text { anchors.right: parent.right; text: host.condition; color: host.fgColor; font.family: host.fontName; font.pixelSize: host.labelSize }
                Text { anchors.right: parent.right; text: "H:" + host.highTemp + "°  L:" + host.lowTemp + "°"; color: host.fgColor; opacity: 0.7; font.family: host.fontName; font.pixelSize: host.labelSize }
            }
        }

        RowLayout {
            id: wideHourly
            width: parent.width; height: parent.height - wideTop.height
            Repeater {
                model: host.hourlyList.slice(0, 6)
                delegate: ColumnLayout {
                    required property var modelData
                    Layout.fillWidth: true; spacing: Math.round(wideHourly.height * 0.04)
                    Text { Layout.alignment: Qt.AlignHCenter; text: modelData.time || modelData.label || ""; color: host.fgColor; opacity: 0.7; font.family: host.fontName; font.pixelSize: Math.max(8, Math.round(host.labelSize * 0.85)) }
                    TintedIcon { Layout.alignment: Qt.AlignHCenter; Layout.preferredWidth: Math.round(wideHourly.height * 0.36); Layout.preferredHeight: Math.round(wideHourly.height * 0.36); source: host.iconPathForCode(modelData.code ?? modelData.weatherCode ?? 0); color: host.fgColor }
                    Text { Layout.alignment: Qt.AlignHCenter; text: host.fmtTemp(modelData.tempC ?? modelData.temp ?? 0) + "°"; color: host.fgColor; font.family: host.fontName; font.pixelSize: Math.max(9, Math.round(host.labelSize * 0.85)) }
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        propagateComposedEvents: true
        onClicked: function(mouse) {
            if (typeof WeatherState !== "undefined" && WeatherState.reload) WeatherState.reload()
            mouse.accepted = false
        }
    }
}
