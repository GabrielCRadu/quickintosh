// SPDX-License-Identifier: GPL-3.0-only
// Ported from jaxparrow07/liquidglass-kde-widgets (packages/calendar/contents/ui/main.qml).
// Original copyright: Jack Faith (https://github.com/jaxparrow07/liquidglass-kde-widgets).
// Adapted for Quickshell / Quickintosh using CalendarState (khal) and bundled SIL OFL DM Sans.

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

    readonly property color glassTint: (host.isGlass && host.isLight) ? "#ffffff" : "#000000"
    readonly property color fgColor: host.isGlass
        ? (host.isLight ? "#1A1B1E" : "#ffffff")
        : (host.isSolidMode ? (host.realLight ? "#1A1B1E" : "#ffffff")
                            : (host.look ? host.look.primary : "#ffffff"))
    readonly property color accentRed: host.realLight ? "#D70015" : "#FF3B30"
    readonly property color todayAccent: host.isGlass ? (host.isLight ? host.accentRed : "#ffffff") : host.accentRed
    readonly property color solidBgColor: host.realLight ? "#ffffff" : "#1A1B1E"
    readonly property bool _cardLight: host.realLight || (host.isGlass && host.isLight)
    readonly property color cardBg: host._cardLight ? Qt.rgba(0, 0, 0, 0.08) : Qt.rgba(1, 1, 1, 0.10)

    FontLoader {
        id: dmSans
        source: Qt.resolvedUrl("../../../assets/fonts/creative/dmsans/DMSans[opsz,wght].ttf")
    }
    readonly property bool hasUserFont: !!(host.widgetData?.widgetFont && host.widgetData.widgetFont.length > 0)
    readonly property string fontName: hasUserFont ? host.widgetData.widgetFont : dmSans.name

    property date today: host.simulatedDate !== null ? host.simulatedDate : new Date()
    readonly property int viewYear: today.getFullYear()
    readonly property int viewMonth: today.getMonth()
    readonly property int firstDow: host.widgetData?.lgFirstDayOfWeek ?? 0

    readonly property var monthNames: [
        I18n.tr("January"), I18n.tr("February"), I18n.tr("March"), I18n.tr("April"),
        I18n.tr("May"), I18n.tr("June"), I18n.tr("July"), I18n.tr("August"),
        I18n.tr("September"), I18n.tr("October"), I18n.tr("November"), I18n.tr("December")
    ]
    readonly property var weekdayShort: firstDow === 1
        ? ["M", "T", "W", "T", "F", "S", "S"]
        : ["S", "M", "T", "W", "T", "F", "S"]

    function isWeekendCol(col) {
        return firstDow === 1 ? (col === 5 || col === 6) : (col === 0 || col === 6)
    }

    readonly property var monthDays: {
        const first = new Date(host.viewYear, host.viewMonth, 1)
        let offset = first.getDay() - host.firstDow
        if (offset < 0) offset += 7
        const last = new Date(host.viewYear, host.viewMonth + 1, 0).getDate()
        const out = new Array(42)
        for (let i = 0; i < 42; i++) {
            const d = i - offset + 1
            out[i] = (d < 1 || d > last) ? 0 : d
        }
        return out
    }

    onSimulatedDateChanged: host.today = host.simulatedDate !== null ? host.simulatedDate : new Date()

    Timer {
        interval: 60 * 1000
        repeat: true
        running: host.simulatedDate === null && !host.isSnapshot && host.visible
            && !(host.desktopWidget && typeof RenderingState !== "undefined" && (!!RenderingState.desktopHidden || !!RenderingState.covered))
        onTriggered: {
            const n = new Date()
            if (n.getDate() !== host.today.getDate() || n.getMonth() !== host.today.getMonth())
                host.today = n
        }
    }

    // Opt-in extended lookahead ([7, 14, 30, 60] days) without changing existing widgets' 3d `CalendarState.events`.
    readonly property var _lookaheadPresets: [7, 14, 30, 60]
    readonly property int lookaheadDays: {
        const idx = host.widgetData?.lgEventLookaheadDays ?? 2
        return (idx >= 0 && idx < _lookaheadPresets.length) ? _lookaheadPresets[idx] : 30
    }
    function _requestExtended() {
        if (typeof CalendarState !== "undefined" && CalendarState.fetchExtended)
            CalendarState.fetchExtended(host.lookaheadDays)
    }
    onLookaheadDaysChanged: host._requestExtended()
    Component.onCompleted: host._requestExtended()
    Connections {
        target: typeof CalendarState !== "undefined" ? CalendarState : null
        function onAvailableChanged() { if (CalendarState.available) host._requestExtended() }
    }

    // Group CalendarState.extendedEvents (or fallback events) into today / this week / upcoming
    readonly property var eventRows: {
        const ext = (typeof CalendarState !== "undefined" && CalendarState.extendedEvents) ? CalendarState.extendedEvents : []
        const base = (typeof CalendarState !== "undefined" && CalendarState.events) ? CalendarState.events : []
        const list = (ext && ext.length > 0) ? ext : base
        if (!list || list.length === 0) return []
        const todayStart = new Date(host.today.getFullYear(), host.today.getMonth(), host.today.getDate())
        const dow = todayStart.getDay()
        const daysToNextWeek = host.firstDow === 1 ? (dow === 0 ? 1 : (8 - dow)) : (dow === 0 ? 7 : (7 - dow))
        const weekEnd = new Date(todayStart.getTime() + daysToNextWeek * 86400000)
        const cutoff = new Date(todayStart.getTime() + host.lookaheadDays * 86400000)
        const todayStr = Qt.formatDate(todayStart, "yyyy-MM-dd")
        const todayItems = [], weekItems = [], laterItems = []
        for (let i = 0; i < list.length; i++) {
            const ev = list[i]
            const parts = String(ev.day || "").split("-").map(Number)
            const evDate = parts.length === 3 ? new Date(parts[0], parts[1] - 1, parts[2]) : null
            if (evDate && (evDate < todayStart || evDate >= cutoff)) continue
            const row = {
                isHeader: false,
                title: ev.title || "",
                timeLabel: ev.allDay ? I18n.tr("All day") : (ev.time || ""),
                pillColor: i % 3 === 0 ? "#4B9EFF" : (i % 3 === 1 ? "#FF9500" : "#34C759")
            }
            if (ev.day === todayStr) todayItems.push(row)
            else if (evDate && evDate < weekEnd) {
                row.timeLabel = Qt.formatDate(evDate, "ddd d")
                weekItems.push(row)
            } else {
                row.timeLabel = evDate ? Qt.formatDate(evDate, "MMM d") : ev.day
                laterItems.push(row)
            }
        }
        const out = []
        if (todayItems.length > 0) {
            out.push({ isHeader: true, title: I18n.tr("Events today") })
            for (const e of todayItems) out.push(e)
        }
        if (weekItems.length > 0) {
            out.push({ isHeader: true, title: I18n.tr("This week") })
            for (const e of weekItems) out.push(e)
        }
        if (laterItems.length > 0) {
            out.push({ isHeader: true, title: I18n.tr("Upcoming") })
            for (const e of laterItems) out.push(e)
        }
        return out
    }

    readonly property bool isWide: host.width >= host.height * 1.65
    readonly property bool autoFont: host.widgetData?.lgAutoFontSize !== false
    readonly property real labelSize: autoFont
        ? Math.max(9, Math.round(host.height * 0.058))
        : (host.widgetData?.lgGridFontSize ?? 13)
    readonly property real eventSize: autoFont
        ? Math.max(9, Math.round(host.height * 0.052))
        : (host.widgetData?.lgEventFontSize ?? 12)
    readonly property real eventHeaderSize: Math.round(host.eventSize * 1.12)
    readonly property real wideGap: autoFont ? Math.round(host.height * 0.04) : Math.round(host.labelSize * 0.69)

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

    // Left panel: Events (wide mode)
    Item {
        id: leftPanel
        visible: host.isWide
        anchors {
            top: parent.top; left: parent.left; bottom: parent.bottom
            right: rightPanel.left; rightMargin: host.wideGap
        }
        readonly property real marginPx: Math.round(host.height * 0.09)
        readonly property real cardSpacing: Math.round(host.height * 0.025)

        Text {
            anchors.centerIn: parent
            width: parent.width * 0.85
            visible: host.eventRows.length === 0
            text: I18n.tr("No upcoming events")
            color: host.fgColor
            opacity: 0.45
            font.family: host.fontName
            font.pixelSize: host.eventHeaderSize
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
        }

        ListView {
            anchors.fill: parent
            anchors.margins: leftPanel.marginPx
            visible: host.eventRows.length > 0
            model: host.eventRows
            spacing: leftPanel.cardSpacing
            clip: true
            interactive: contentHeight > height

            delegate: Item {
                required property var modelData
                required property int index
                width: ListView.view.width
                height: modelData.isHeader
                    ? Math.round(host.eventHeaderSize * 1.4) + (index === 0 ? 0 : leftPanel.cardSpacing)
                    : Math.round(host.eventSize * 2.8)

                Text {
                    visible: modelData.isHeader
                    anchors.left: parent.left
                    anchors.bottom: parent.bottom
                    text: modelData.title || ""
                    color: host.fgColor
                    opacity: 0.55
                    font.family: host.fontName
                    font.pixelSize: host.eventHeaderSize
                    font.weight: host.hasUserFont ? Font.Normal : Font.Normal
                    font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 400 })
                    font.letterSpacing: 0.5
                }

                Item {
                    visible: !modelData.isHeader
                    anchors.fill: parent
                    readonly property real pad: Math.round(height * 0.22)

                    Rectangle {
                        anchors.fill: parent
                        radius: Math.round(parent.height * 0.25)
                        color: host.cardBg
                    }

                    Rectangle {
                        id: pill
                        x: parent.pad
                        y: parent.pad
                        width: 3
                        height: parent.height - 2 * parent.pad
                        radius: 1.5
                        color: modelData.pillColor || "#4B9EFF"
                    }

                    Text {
                        anchors.left: pill.right
                        anchors.leftMargin: 6
                        anchors.right: evTimeText.left
                        anchors.rightMargin: 4
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.title || ""
                        color: host.fgColor
                        font.family: host.fontName
                        font.pixelSize: host.eventSize
                        font.weight: Font.Normal
                        font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 400 })
                        elide: Text.ElideRight
                    }

                    Text {
                        id: evTimeText
                        anchors.right: parent.right
                        anchors.rightMargin: parent.pad
                        anchors.verticalCenter: parent.verticalCenter
                        text: modelData.timeLabel || ""
                        color: host.fgColor
                        opacity: 0.60
                        font.family: host.fontName
                        font.pixelSize: Math.round(host.eventSize * 0.85)
                        font.weight: Font.Normal
                        font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 400 })
                    }
                }
            }
        }
    }

    // Right panel: Month grid
    Item {
        id: rightPanel
        width: host.isWide ? host.height : host.width
        anchors { top: parent.top; right: parent.right; bottom: parent.bottom }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: Math.round(host.height * 0.09)
            anchors.topMargin: Math.round(host.height * 0.14)
            spacing: Math.round(host.height * 0.02)

            Item {
                Layout.fillWidth: true
                Layout.preferredHeight: host.labelSize * 1.4
                TextMetrics {
                    id: sMetrics
                    font.family: host.fontName
                    font.pixelSize: host.labelSize
                    text: host.weekdayShort[0]
                }
                Text {
                    x: Math.max(0, parent.width / 7 / 2 - sMetrics.width / 2)
                    anchors.verticalCenter: parent.verticalCenter
                    text: host.monthNames[host.viewMonth].toUpperCase()
                    color: host.todayAccent
                    font.family: host.fontName
                    font.pixelSize: host.labelSize
                    font.weight: Font.Normal
                    font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 400 })
                    font.letterSpacing: 1
                }
            }

            Row {
                Layout.fillWidth: true
                Layout.preferredHeight: host.labelSize * 1.4
                Repeater {
                    model: 7
                    delegate: Item {
                        required property int index
                        width: parent.width / 7; height: parent.height
                        Text {
                            anchors.centerIn: parent
                            text: host.weekdayShort[index]
                            color: host.fgColor
                            opacity: host.isWeekendCol(index) ? 0.45 : 0.75
                            font.family: host.fontName; font.pixelSize: host.labelSize
                            font.weight: Font.Normal
                            font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 400 })
                        }
                    }
                }
            }

            Item {
                id: gridWrap
                Layout.fillWidth: true
                Layout.fillHeight: true
                readonly property real cellW: width / 7
                readonly property real cellH: height / 6
                readonly property real badgeD: Math.min(cellW, cellH) * 1.02

                Grid {
                    anchors.fill: parent
                    rows: 6; columns: 7
                    Repeater {
                        model: 42
                        delegate: Item {
                            required property int index
                            width: gridWrap.cellW; height: gridWrap.cellH
                            readonly property int day: host.monthDays[index] || 0
                            readonly property bool empty: day === 0
                            readonly property bool isCurrent: !empty && day === host.today.getDate() && host.viewMonth === host.today.getMonth() && host.viewYear === host.today.getFullYear()
                            readonly property bool isWeekend: host.isWeekendCol(index % 7)

                            // Static Canvas badge: destination-out punch-out in glass mode
                            // so blurred wallpaper shows through today's digit (repaints only on day/theme change).
                            Canvas {
                                id: todayBadge
                                visible: isCurrent
                                anchors.centerIn: parent
                                width: parent.width + gridWrap.badgeD * 0.30
                                height: parent.height + gridWrap.badgeD * 0.30
                                readonly property int _day: day
                                readonly property color _badgeCol: host.todayAccent
                                readonly property bool _punchOut: host.isGlass
                                readonly property real _px: host.labelSize
                                readonly property string _font: host.fontName
                                readonly property real _d: gridWrap.badgeD
                                on_DayChanged: requestPaint()
                                on_BadgeColChanged: requestPaint()
                                on_PunchOutChanged: requestPaint()
                                on_PxChanged: requestPaint()
                                on_FontChanged: requestPaint()
                                on_DChanged: requestPaint()
                                onWidthChanged: requestPaint()
                                onPaint: {
                                    const ctx = getContext("2d")
                                    ctx.reset()
                                    const cx = width / 2
                                    const cy = height / 2
                                    ctx.fillStyle = _badgeCol
                                    ctx.beginPath()
                                    ctx.arc(cx + _px * 0.04, cy - _px * 0.05, _d / 2, 0, Math.PI * 2)
                                    ctx.closePath()
                                    ctx.fill()
                                    const px = Math.round(_px)
                                    ctx.font = "400 " + px + "px \"" + _font + "\""
                                    ctx.textAlign = "center"
                                    ctx.textBaseline = "alphabetic"
                                    if (_punchOut) {
                                        ctx.globalCompositeOperation = "destination-out"
                                        ctx.fillStyle = "#ffffff"
                                    } else {
                                        ctx.globalCompositeOperation = "source-over"
                                        ctx.fillStyle = "#ffffff"
                                    }
                                    const txt = String(_day)
                                    const m = ctx.measureText(txt)
                                    const asc = m.actualBoundingBoxAscent || px * 0.72
                                    const desc = m.actualBoundingBoxDescent || px * 0.20
                                    ctx.fillText(txt, cx, cy + (asc - desc) / 2)
                                    ctx.globalCompositeOperation = "source-over"
                                }
                            }

                            Text {
                                anchors.centerIn: parent
                                visible: !empty && !isCurrent
                                text: day
                                color: host.fgColor
                                opacity: isWeekend ? 0.45 : 1.0
                                font.family: host.fontName
                                font.pixelSize: host.labelSize
                                font.weight: Font.Normal
                                font.variableAxes: host.hasUserFont ? ({}) : ({ "wght": 400 })
                            }
                        }
                    }
                }
            }
        }
    }
}
