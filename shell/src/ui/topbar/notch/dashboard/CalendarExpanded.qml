import QtQuick
import QtQuick.Layouts
import qs.services

Item {
    id: calendar
    signal closeRequested()
    property int monthOffset: 0
    readonly property date today: new Date()
    readonly property var page: monthPage(today, monthOffset)
    readonly property int rows: page.weeks
    readonly property var events: CalendarState.available ? CalendarState.events.slice(0, 4) : []
    readonly property color muted: "#8A8A8A"
    readonly property color weekend: "#EC4899"

    // Use civil day numbers. Adding 24-hour intervals across a DST change can skip a date.
    function monthPage(anchor, offset) {
        const year = anchor.getFullYear()
        const month = anchor.getMonth() + offset
        const start = new Date(year, month, 1)
        const previous = new Date(year, month, 0).getDate()
        const count = new Date(year, month + 1, 0).getDate()
        const padding = start.getDay() || 7
        return {
            year: start.getFullYear(), month: start.getMonth(),
            previous: previous, first: 2 - padding, last: count,
            weeks: Math.ceil((padding - 1 + count) / 7),
            highlight: offset === 0 ? anchor.getDate()
                : offset === 1 ? anchor.getDate() - previous
                : offset === -1 ? count + anchor.getDate() : null
        }
    }

    component Caption: Text {
        font { family: "SF Pro Text"; pixelSize: 12 }
        color: "white"
    }
    component Rule: Rectangle {
        color: "#262626"
        Layout.preferredWidth: 1
        Layout.fillHeight: true
        Layout.topMargin: 4
        Layout.bottomMargin: 4
    }
    component Move: Rectangle {
        id: control
        required property string label
        required property int delta
        implicitHeight: 24
        implicitWidth: title.implicitWidth + (delta ? 8 : 16)
        color: delta ? "transparent" : "#1F1F1F"
        radius: height / 2
        Caption {
            id: title
            text: control.label
            font.pixelSize: control.delta ? 18 : 12
            anchors.centerIn: parent
        }
        MouseArea {
            cursorShape: Qt.PointingHandCursor
            anchors.fill: parent
            onClicked: calendar.monthOffset = control.delta ? calendar.monthOffset + control.delta : 0
        }
    }

    component Side: ColumnLayout {
        required property int extent
        Layout.preferredWidth: extent
        Layout.maximumWidth: extent
        Layout.fillWidth: false
        Layout.fillHeight: true
    }

    RowLayout {
        spacing: 14
        anchors { fill: parent; margins: 8 }
        Side {
            extent: 170
            spacing: 2
            Item { Layout.fillHeight: true }
            Caption {
                text: {
                    const name = Qt.locale(I18n.lang).monthName(calendar.page.month, Locale.LongFormat)
                    return name.slice(0, 1).toUpperCase() + name.slice(1)
                }
                font { bold: true; pixelSize: 28 }
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Caption { text: calendar.page.year; font.pixelSize: 15; color: calendar.muted }
            RowLayout {
                spacing: 4
                Layout.topMargin: 8
                Move { delta: -1; label: I18n.tr("‹") }
                Move { delta: 0; label: I18n.tr("Aujourd'hui") }
                Move { delta: 1; label: I18n.tr("›") }
            }
            Item { Layout.fillHeight: true }
        }
        Rule {}
        Item {
            id: table
            Layout.fillWidth: true
            Layout.fillHeight: true
            Layout.preferredWidth: 1
            readonly property real line: height / (1 + calendar.rows)
            readonly property real column: width / 7
            Row {
                Repeater {
                    model: ["L", "M", "M", "J", "V", "S", "D"]
                    Item {
                        id: heading
                        required property int index
                        required property string modelData
                        width: table.column
                        height: table.line
                        Caption {
                            text: heading.modelData
                            font { pixelSize: 11; bold: true }
                            color: heading.index < 5 ? calendar.muted : calendar.weekend
                            anchors.centerIn: parent
                        }
                    }
                }
            }
            Grid {
                y: table.line
                columns: 7
                Repeater {
                    model: 7 * calendar.rows
                    Item {
                        id: day
                        required property int index
                        readonly property int number: calendar.page.first + index
                        readonly property bool selected: number === calendar.page.highlight
                        readonly property bool adjacent: number < 1 || number > calendar.page.last
                        width: table.column
                        height: table.line
                        Rectangle {
                            visible: day.selected
                            color: Theme.accent
                            width: Math.min(24, table.line)
                            height: width
                            radius: width / 2
                            anchors.centerIn: parent
                        }
                        Caption {
                            text: day.number < 1 ? calendar.page.previous + day.number
                                : day.number > calendar.page.last ? day.number - calendar.page.last : day.number
                            font.bold: day.selected
                            color: day.selected ? "white" : day.adjacent ? "#4A4A4A"
                                : day.index % 7 < 5 ? "white" : calendar.weekend
                            anchors.centerIn: parent
                        }
                    }
                }
            }
        }
        Rule {}
        Side {
            extent: 190
            spacing: 6
            RowLayout {
                Layout.fillWidth: true
                Caption { color: calendar.muted; font.bold: true; text: I18n.tr("Agenda") }
                Item { Layout.fillWidth: true }
                CtrlButton {
                    size: 14
                    icon: "notch/minimize-2.svg"
                    onClicked: calendar.closeRequested()
                }
            }
            Caption {
                color: "#C0C0C0"
                text: I18n.tr("Rien de prévu aujourd'hui")
                visible: !calendar.events.length
                elide: Text.ElideRight
                Layout.fillWidth: true
            }
            Repeater {
                model: calendar.events
                Caption {
                    required property var modelData
                    text: [modelData.time, modelData.title].join("  ")
                    verticalAlignment: Text.AlignVCenter
                    elide: Text.ElideRight
                    Layout.fillWidth: true
                    Layout.preferredHeight: 18
                }
            }
            Item { Layout.fillHeight: true }
        }
    }
}
