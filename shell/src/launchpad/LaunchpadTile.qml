import QtQuick
import QtQuick.Effects
import qs.services

// An application or a folder with its name. The item stands on the centre of the icon and has no size.
Item {
    id: tile
    required property var metrics
    property real pixelRatio: 1
    property string name: ""
    // One address for an application, those of the first nine for a folder.
    property var icons: []
    property bool folder: false
    property bool loaded: true
    property bool fresh: false
    property bool held: false
    property bool selected: false
    property bool goal: false
    property bool jiggles: false
    property bool removable: false
    property real iconScale: 1
    property real nameOpacity: 1
    // The plate of a folder is as large as the plates that applications draw inside their icons.
    readonly property real plate: metrics.icon * .805

    Rectangle {
        visible: tile.selected
        width: tile.metrics.icon + 31
        height: tile.metrics.icon + 43
        x: -width / 2
        y: -tile.metrics.icon / 2 - 15
        radius: 8
        color: "#28000000"
    }
    Item {
        id: shaken
        // Every icon keeps its own time.
        readonly property int beat: 110 + Math.round(Math.random() * 30)
        readonly property bool moves: tile.jiggles && ShellMotion.motionScale > 0 && tile.visible
        onMovesChanged: if (!moves) rotation = 0
        SequentialAnimation on rotation {
            running: shaken.moves
            loops: Animation.Infinite
            NumberAnimation { to: 1.5; duration: shaken.beat; easing.type: Easing.InOutSine }
            NumberAnimation { to: -1.5; duration: shaken.beat; easing.type: Easing.InOutSine }
        }
        Item {
            id: art
            width: tile.metrics.icon
            height: width
            x: -width / 2
            y: -height / 2
            scale: tile.iconScale
            layer.enabled: tile.held
            layer.textureSize: Qt.size(Math.ceil(width * tile.pixelRatio), Math.ceil(height * tile.pixelRatio))
            layer.effect: MultiEffect { colorization: .45; colorizationColor: "black" }
            Loader {
                anchors.fill: parent
                active: tile.loaded
                sourceComponent: tile.folder ? plate : icon
            }
        }
        Row {
            id: label
            readonly property real room: Math.max(24, tile.metrics.column - 14)
            x: Math.round(-width / 2)
            y: Math.round(tile.metrics.icon / 2 + 11 - height / 2)
            spacing: 4
            opacity: tile.nameOpacity
            Rectangle {
                visible: tile.fresh
                anchors.verticalCenter: parent.verticalCenter
                width: 7
                height: 7
                radius: 3.5
                color: "#3d9bff"
            }
            Text {
                width: Math.min(implicitWidth, label.room - (tile.fresh ? 11 : 0))
                text: tile.name
                textFormat: Text.PlainText
                elide: Text.ElideMiddle
                maximumLineCount: 1
                color: "white"
                style: Text.Raised
                styleColor: "#50000000"
                font.family: "SF Pro Text"
                font.pixelSize: 13
                font.letterSpacing: .3
                // Native glyphs cannot turn with the icon.
                renderType: tile.jiggles ? Text.QtRendering : TextRendering.at(tile.pixelRatio)
            }
        }
        Loader {
            active: tile.jiggles && tile.removable
            x: -tile.plate / 2
            y: -tile.plate / 2
            sourceComponent: Item {
                Rectangle {
                    width: 21
                    height: 21
                    x: -10.5
                    y: -10.5
                    radius: 10.5
                    color: "#f2f2f4"
                    border.width: 1
                    border.color: "#30000000"
                    Repeater {
                        model: [45, -45]
                        Rectangle {
                            required property int modelData
                            anchors.centerIn: parent
                            width: 11
                            height: 1.8
                            radius: 1
                            rotation: modelData
                            color: "#707074"
                            antialiasing: true
                        }
                    }
                }
            }
        }
    }

    Component {
        id: icon
        // The plates in these icons are a little larger than those of macOS.
        Image {
            anchors.fill: parent
            anchors.margins: tile.metrics.icon * .025
            source: tile.icons[0] || ""
            sourceSize: Qt.size(Math.ceil(tile.metrics.icon * tile.pixelRatio), Math.ceil(tile.metrics.icon * tile.pixelRatio))
            fillMode: Image.PreserveAspectFit
            asynchronous: true
            smooth: true
        }
    }
    Component {
        id: plate
        Item {
            Rectangle {
                anchors.centerIn: parent
                width: tile.plate
                height: width
                scale: tile.goal ? 1.14 : 1
                radius: width * .2
                color: "#70ffffff"
                Behavior on scale { NumberAnimation { duration: ShellMotion.duration(160); easing.type: Easing.OutCubic } }
                Repeater {
                    model: tile.icons
                    Image {
                        required property var modelData
                        required property int index
                        width: tile.plate * .215
                        height: width
                        x: tile.plate * (.22 + .28 * (index % 3)) - width / 2
                        y: tile.plate * (.22 + .28 * Math.floor(index / 3)) - height / 2
                        source: modelData
                        sourceSize: Qt.size(64, 64)
                        mipmap: true
                        fillMode: Image.PreserveAspectFit
                        asynchronous: true
                    }
                }
            }
        }
    }
}
