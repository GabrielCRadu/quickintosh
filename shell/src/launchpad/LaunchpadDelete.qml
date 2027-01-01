import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services

// Asks before an application is deleted. It points at the icon that was chosen.
Item {
    id: root
    property string name: ""
    property string icon: ""
    property real pixelRatio: 1
    // Centre of the icon, and half of its size.
    property point at
    property real reach: 40
    signal cancelled()
    signal confirmed()
    readonly property bool below: at.y + reach + 30 + panel.height < height

    Rectangle {
        width: 18
        height: 18
        rotation: 45
        x: root.at.x - 9
        y: root.below ? panel.y - 7 : panel.y + panel.height - 11
        color: panel.color
    }
    Rectangle {
        id: panel
        objectName: "launchpad-delete"
        x: Math.round(Math.max(12, Math.min(root.width - width - 12, root.at.x - width / 2)))
        y: Math.round(root.below ? root.at.y + root.reach + 14 : root.at.y - root.reach - 14 - height)
        width: 340
        height: body.implicitHeight + 32
        radius: 12
        color: Theme.isLight ? "#f0f0f2" : "#323236"
        MouseArea { anchors.fill: parent }
        RowLayout {
            id: body
            anchors { left: parent.left; right: parent.right; top: parent.top; margins: 16 }
            spacing: 14
            Image {
                Layout.alignment: Qt.AlignTop
                Layout.preferredWidth: 52
                Layout.preferredHeight: 52
                source: root.icon
                sourceSize: Qt.size(104, 104)
                fillMode: Image.PreserveAspectFit
            }
            ColumnLayout {
                Layout.fillWidth: true
                spacing: 14
                Text {
                    Layout.fillWidth: true
                    text: I18n.tr("Are you sure you want to delete the application “%1”?").arg(root.name)
                    textFormat: Text.PlainText
                    wrapMode: Text.WordWrap
                    color: Theme.isLight ? "#1d1d1f" : "white"
                    font.family: "SF Pro Text"
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    renderType: TextRendering.at(root.pixelRatio)
                }
                RowLayout {
                    Layout.alignment: Qt.AlignRight
                    spacing: 8
                    TahoeButton { objectName: "launchpad-delete-cancel"; text: I18n.tr("Cancel"); focusPolicy: Qt.NoFocus; onClicked: root.cancelled() }
                    TahoeButton { objectName: "launchpad-delete-confirm"; text: I18n.tr("Delete"); highlighted: true; focusPolicy: Qt.NoFocus; onClicked: root.confirmed() }
                }
            }
        }
    }
}
