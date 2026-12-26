import QtQuick
import QtQuick.Layouts
import qs.services

WidgetBase {
    id: card

    required property bool multiline
    required property color accent
    required property string title
    required property string emptyMessage
    required property var entries
    required property Component rowDelegate
    signal editorRequested()

    readonly property bool compact: size === "s"
    readonly property real k: Math.min(width / (compact ? 140 : 330),
                                       height / (size === "l" ? 326 : 140))
    readonly property string bodyFont: widgetData?.widgetFont || "SF Pro Text"
    readonly property string titleFont: widgetData?.widgetFont || "SF Pro Display"
    readonly property color actionTint: multiline ? Qt.rgba(1, 0.84, 0.04, 0.22)
                                                  : Qt.rgba(accent.r, accent.g, accent.b, 0.22)
    property bool adding: false
    property int pendingCount: 0
    property alias badge: badgeSlot.data
    property alias form: formSlot.data


    Component.onDestruction: if (adding) WidgetState.typing = false
    HoverHandler { id: hover }
    MouseArea {
        anchors.fill: parent
        onPressed: event => {
            card.forceActiveFocus()
            event.accepted = false
        }
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: card.k * (card.multiline ? 8 : 6)
        RowLayout {
            Layout.fillWidth: true
            spacing: card.k * (card.multiline ? 6 : 8)
            Item {
                id: badgeSlot
                visible: card.multiline
                Layout.preferredWidth: card.k * 18
                Layout.preferredHeight: card.k * 18
            }
            Text {
                text: card.title
                color: card.accent
                font { family: card.titleFont; weight: Font.Bold; pixelSize: card.k * 14 }
                Layout.fillWidth: true
                renderType: Text.CurveRendering
                elide: Text.ElideRight
            }
            Rectangle {
                Layout.preferredWidth: 20 * card.k
                Layout.preferredHeight: 20 * card.k
                radius: 10 * card.k
                opacity: hover.hovered || card.adding ? 1 : 0
                visible: opacity > 0.01
                color: addArea.containsMouse ? card.actionTint : "transparent"
                rotation: card.adding ? 45 : 0
                scale: addArea.pressed ? 0.88 : 1

                Behavior on opacity { NumberAnimation { duration:ShellMotion.duration(220); easing.type: Easing.OutCubic } }
                Behavior on rotation { NumberAnimation { duration:ShellMotion.duration(320); easing.type: Easing.OutBack; easing.overshoot: 2 } }
                Behavior on scale { NumberAnimation { duration:ShellMotion.duration(200); easing.type: Easing.OutQuint } }

                Rectangle { anchors.centerIn: parent; width: 11 * card.k; height: 1.7 * card.k; radius: 1; color: card.accent }
                Rectangle { anchors.centerIn: parent; width: 1.7 * card.k; height: 11 * card.k; radius: 1; color: card.accent }

                MouseArea {
                    id: addArea
                    anchors.fill: parent
                    anchors.margins: -4
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: padActivate()
                    function padActivate() { card.editorRequested() }
                }
            }
            Text {
                visible: !card.multiline
                text: card.pendingCount
                color: card.accent
                font { family: card.titleFont; weight: Font.Bold; pixelSize: card.k * 22 }
                renderType: Text.CurveRendering
            }
        }
        Item {
            id: formSlot
            Layout.fillWidth: true
            Layout.fillHeight: card.compact && card.multiline
            Layout.preferredHeight: card.multiline ? 54 * card.k : (card.adding ? 22 * card.k : 0)
            visible: card.multiline ? card.adding : Layout.preferredHeight > 0.5
            Behavior on Layout.preferredHeight {
                enabled: !card.multiline
                NumberAnimation { duration: ShellMotion.duration(280); easing.type: Easing.OutQuint }
            }
        }
        Text {
            visible: !card.entries.length && !card.adding
            Layout.fillWidth: true
            text: card.emptyMessage
            font { family: card.bodyFont; pixelSize: card.k * 13 }
            renderType: Text.CurveRendering
            color: card.look.secondary
        }
        Flickable {
            id: viewport
            visible: !(card.compact && card.multiline && card.adding)
            Layout.fillHeight: true
            Layout.fillWidth: true
            boundsBehavior: Flickable.StopAtBounds
            interactive: card.multiline || contentHeight - height > 2
            clip: true
            contentHeight: rows.implicitHeight
            contentWidth: width

            ColumnLayout {
                id: rows
                spacing: card.multiline ? 0 : card.k * 7
                width: viewport.width
                Repeater {
                    delegate: card.rowDelegate
                    model: card.entries
                }
            }
        }
    }
}
