import QtQuick
import QtQuick.Controls.impl as Impl
import qs.services

// "Search" stands in the middle until the field is used; then the text starts at its left edge.
Rectangle {
    id: root
    property alias text: input.text
    property alias input: input
    property real pixelRatio: 1
    property bool used: false
    readonly property bool active: used || input.text !== "" || input.preeditText !== ""
    implicitWidth: 250
    implicitHeight: 25
    radius: 5
    color: "#10ffffff"
    border.width: 1
    border.color: "#36ffffff"

    Row {
        id: hint
        x: root.active ? 7 : (root.width - width) / 2
        anchors.verticalCenter: parent.verticalCenter
        spacing: 6
        Impl.IconImage {
            anchors.verticalCenter: parent.verticalCenter
            width: 13
            height: 13
            sourceSize: Qt.size(26, 26)
            source: Qt.resolvedUrl("../assets/icons/search.svg")
            color: "#e6ffffff"
        }
        Text {
            visible: !root.active
            text: I18n.tr("Search")
            color: "#70ffffff"
            font.family: "SF Pro Text"
            font.pixelSize: 15
            font.weight: Font.Light
            renderType: TextRendering.at(root.pixelRatio)
        }
    }
    MouseArea {
        anchors.fill: parent
        cursorShape: Qt.IBeamCursor
        onPressed: mouse => { root.used = true; input.forceActiveFocus(); mouse.accepted = false }
    }
    TextInput {
        id: input
        objectName: "launchpad-search"
        anchors { left: parent.left; leftMargin: 27; right: clear.left; top: parent.top; bottom: parent.bottom }
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        color: "white"
        selectionColor: "#80ffffff"
        selectByMouse: true
        cursorVisible: activeFocus && root.active
        font.family: "SF Pro Text"
        font.pixelSize: 14
        renderType: TextRendering.at(root.pixelRatio)
        Accessible.role: Accessible.EditableText
        Accessible.name: I18n.tr("Search")
    }
    Item {
        id: clear
        objectName: "launchpad-clear"
        anchors { right: parent.right; top: parent.top; bottom: parent.bottom }
        width: visible ? 25 : 6
        visible: input.text !== ""
        Rectangle {
            anchors.centerIn: parent
            width: 13
            height: 13
            radius: 6.5
            color: "#a0ffffff"
            Repeater {
                model: [45, -45]
                Rectangle {
                    required property int modelData
                    anchors.centerIn: parent
                    width: 7
                    height: 1.2
                    rotation: modelData
                    color: "#c0202024"
                    antialiasing: true
                }
            }
        }
        MouseArea { anchors.fill: parent; onClicked: input.text = "" }
        Accessible.role: Accessible.Button
        Accessible.name: I18n.tr("Clear")
        Accessible.onPressAction: input.text = ""
    }
}
