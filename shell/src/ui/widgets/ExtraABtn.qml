import QtQuick
import qs.services
import qs.components

Item {
    id: action
    signal clicked()
    property bool enabledBtn: true
    property color fillColor: Qt.rgba(1, 1, 1, .12)
    property color col: "white"
    property string icon: ""
    property string glyph: ""
    property string xglyph: ""
    property real gw: 20
    property real gh: 20
    property bool flag: false
    property real level: 2

    opacity: !enabledBtn ? .4 : input.pressed ? .6 : 1
    scale: input.pressed ? .86 : 1
    Behavior on scale {
        NumberAnimation { easing.type: Easing.OutBack; duration: ShellMotion.duration(180) }
    }

    Rectangle {
        color: action.fillColor
        radius: width / 2
        width: Math.min(action.height, action.width)
        height: width
        anchors.centerIn: parent
        Behavior on color { ColorAnimation { duration: ShellMotion.duration(200) } }
    }
    Item {
        width: action.gw
        height: action.gh
        anchors.centerIn: parent
        PlayerGlyph {
            kind: action.glyph
            col: action.col
            anchors.fill: parent
            visible: kind.length > 0
        }
        ExtraAGlyph {
            kind: action.xglyph
            color: action.col
            level: action.level
            flag: action.flag
            anchors.fill: parent
            visible: kind.length > 0
        }
    }
    CFVI {
        size: Math.round(action.gw)
        color: action.col
        icon: action.icon
        visible: action.icon.length > 0
        anchors.centerIn: parent
    }
    MouseArea {
        id: input
        cursorShape: Qt.PointingHandCursor
        enabled: action.enabledBtn
        onClicked: action.clicked()
        anchors.fill: parent
    }
}
