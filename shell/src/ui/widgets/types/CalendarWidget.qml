import QtQuick
import Quickshell
import qs.services

WidgetBase {
    id: card
    fullBleed: true

    SystemClock { id: clock; precision: SystemClock.Minutes }
    readonly property var locale: Qt.locale(I18n.lang)
    readonly property int year: clock.date.getFullYear()
    readonly property int month: clock.date.getMonth()
    readonly property int day: clock.date.getDate()
    readonly property string title: locale.standaloneMonthName(month, Locale.LongFormat)
    readonly property int start: widgetData?.calendarFirstDay >= 0
        ? widgetData.calendarFirstDay : locale.firstDayOfWeek % 7
    readonly property int lead: (clock.date.getDay() - (day - 1) % 7 - start + 14) % 7
    readonly property int days: new Date(year, month + 1, 0).getDate()
    readonly property var agenda: size === "m" && widgetData?.calendarEvents !== false && CalendarState.available
        ? CalendarState.events.slice(0, 3) : []

    readonly property real unit: Math.min(width / (size === "s" ? 158 : size === "m" ? 338 : 354),
                                          height / (size === "l" ? 354 : 158))
    readonly property bool light: look?.light ?? false
    readonly property color ink: light ? Qt.rgba(0, 0, 0, .86) : Qt.rgba(1, 1, 1, .96)
    readonly property color muted: light ? Qt.rgba(0, 0, 0, .45) : Qt.rgba(1, 1, 1, .55)
    readonly property color divider: light ? Qt.rgba(0, 0, 0, .12) : Qt.rgba(1, 1, 1, .16)
    readonly property color highlight: light ? "#FF3B30" : "#FF453A"

    component Label: Text {
        property bool display: false
        property real points: 13
        color: card.muted
        font.family: card.widgetData?.widgetFont || (display ? "SF Pro Display" : "SF Pro Text")
        font.pixelSize: points * card.unit
        font.weight: Font.DemiBold
        renderType: Text.CurveRendering
    }
    component Heading: Label {
        elide: Text.ElideRight
        font.weight: Font.Bold
        color: card.highlight
    }

    Loader {
        anchors.fill: parent
        sourceComponent: card.agenda.length ? appointments : monthView
    }
    Component {
        id: monthView
        Item {
            readonly property bool small: card.size === "s"
            readonly property bool wide: card.size === "m"
            function pixels(a, b, c) {
                return Math.round((small ? a : wide ? b : c) * card.unit)
            }
            Item {
                id: table
                x: parent.pixels(12, 172, 15)
                y: parent.pixels(32, 11, 58)
                width: card.size === "l" ? Math.round(card.width - 30 * card.unit) : parent.pixels(134, 152, 308)
                readonly property real column: width / 7
                readonly property int header: parent.pixels(16, 18, 24)
                readonly property int stride: parent.pixels(16.7, 19.5, 44)
                readonly property int diameter: 2 * parent.pixels(8.5, 9, 16.5)
                function leftAt(slot) {
                    return Math.round((slot % 7 + .5) * column) - diameter / 2
                }
                function topAt(slot) {
                    return header + Math.floor(slot / 7) * stride + Math.round((stride - diameter) / 2)
                }
                Repeater {
                    model: 7
                    Label {
                        required property int index
                        text: card.locale.dayName((card.start + index) % 7, Locale.NarrowFormat).toUpperCase()
                        points: card.size === "s" ? 10.5 : card.size === "m" ? 11 : 13
                        x: Math.round((index + .5) * table.column - implicitWidth / 2)
                        y: Math.round((table.header - implicitHeight) / 2)
                    }
                }
                Rectangle {
                    readonly property int slot: card.lead + card.day - 1
                    color: card.highlight
                    width: table.diameter
                    height: width
                    radius: width / 2
                    x: table.leftAt(slot)
                    y: table.topAt(slot)
                }
                Repeater {
                    model: card.days
                    Label {
                        required property int index
                        readonly property bool selected: index + 1 === card.day
                        text: index + 1
                        x: table.leftAt(card.lead + index)
                        y: table.topAt(card.lead + index)
                        width: table.diameter
                        height: width
                        points: card.size === "s" ? 11.5 : card.size === "m" ? 12.5 : 19
                        color: selected ? "white" : card.ink
                        font.weight: selected ? Font.Bold : Font.DemiBold
                        verticalAlignment: Text.AlignVCenter
                        horizontalAlignment: Text.AlignHCenter
                    }
                }
            }
            Rectangle {
                visible: card.size === "l"
                x: 15 * card.unit
                y: table.y + table.header
                width: card.width - 2 * x
                height: 1
                color: card.divider
            }
        }
    }

    Component {
        id: appointments
        Item {
            Column {
                x: 178 * card.unit
                y: 16 * card.unit
                spacing: 7 * card.unit
                width: card.width - x - 15 * card.unit
                Repeater {
                    model: card.agenda
                    Item {
                        id: entry
                        required property var modelData
                        width: parent.width
                        height: Math.max(bar.height, details.height)
                        Rectangle {
                            id: bar
                            color: Theme.accent
                            height: 30 * card.unit
                            width: 3 * card.unit
                            radius: width / 2
                        }
                        Column {
                            id: details
                            anchors.verticalCenter: parent.verticalCenter
                            x: 11 * card.unit
                            width: parent.width - x
                            Label {
                                text: entry.modelData.title
                                color: card.ink
                                points: 12.5
                                width: parent.width
                                elide: Text.ElideRight
                            }
                            Label {
                                text: entry.modelData.time
                                points: 11
                                width: parent.width
                                elide: Text.ElideRight
                            }
                        }
                    }
                }
            }
        }
    }

    Loader {
        anchors.fill: parent
        sourceComponent: card.size === "l" ? banner : summary
    }
    Component {
        id: banner
        Item {
            Row {
                x: 15 * card.unit
                y: 13 * card.unit
                spacing: 7 * card.unit
                Label { text: card.title; display: true; points: 26; color: card.highlight }
                Label { text: card.year; display: true; points: 26 }
            }
        }
    }
    Component {
        id: summary
        Item {
            Heading {
                x: (card.size === "s" ? 13 : 15) * card.unit
                y: (card.size === "s" ? 10 : 14) * card.unit
                width: card.size === "s" ? card.width - 2 * x : 142 * card.unit
                text: (card.size === "s" ? card.title :
                    card.locale.dayName(clock.date.getDay(), Locale.LongFormat)).toUpperCase()
            }
            Loader {
                active: card.size === "m"
                anchors.fill: parent
                sourceComponent: Item {
                    Rectangle {
                        x: 164 * card.unit
                        y: 16 * card.unit
                        height: card.height - 2 * y
                        width: 1
                        color: card.divider
                    }
                    Label {
                        x: 14 * card.unit
                        y: 30 * card.unit
                        text: card.day
                        color: card.ink
                        display: true
                        points: 58
                        font.weight: Font.Light
                    }
                    Label {
                        x: 15 * card.unit
                        y: card.height - 14 * card.unit - implicitHeight
                        width: 142 * card.unit
                        elide: Text.ElideRight
                        text: card.title + " " + card.year
                        points: 14
                    }
                }
            }
        }
    }
}
