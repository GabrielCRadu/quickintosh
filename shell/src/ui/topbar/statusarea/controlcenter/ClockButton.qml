import QtQuick
import qs.components
import qs.services

Rectangle {
    id: button
    property alias text: label.text
    property bool primary: false
    Accessible.role: Accessible.Button
    Accessible.name: text
    Accessible.onPressAction: activated()
    property bool danger: false
    signal activated()
    width: 90
    height: 32
    radius: 8
    color: primary ? (area.containsMouse ? Qt.lighter(Theme.accent, 1.08) : Theme.accent) : danger ? (area.containsMouse ? "#40ff453a" : "#20ff453a") : (area.containsMouse ? "#28ffffff" : "#18ffffff")
    CFText {
        id: label
        anchors.centerIn: parent
        width: parent.width - 6
        horizontalAlignment: Text.AlignHCenter
        fontSizeMode: Text.HorizontalFit
        minimumPixelSize: 10
        elide: Text.ElideRight
        font.pixelSize: 12
        color: button.primary ? (Theme.luma(Theme.accent) > 0.46 ? "#17171a" : "#fff") : button.danger ? "#ff453a" : Theme.ink(parent, false)
    }
    MouseArea {
        id: area
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: padActivate()
        function padActivate() { button.activated() }
    }
}
