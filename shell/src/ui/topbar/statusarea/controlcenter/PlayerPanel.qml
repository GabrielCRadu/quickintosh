import QtQuick
import Quickshell.Services.Pipewire
import qs.components
import qs.services

// The music tile grown to the full grid. It follows the position only while it is open.
Item {
    id: root
    required property bool opened
    required property string art
    required property string title
    readonly property real position: MprisState.position
    readonly property real length: MprisState.length
    // The other players, as in macOS. The artwork gives them its room: the panel keeps its height.
    readonly property var others: MprisState.players.filter(player => player !== MprisState.activePlayer)
    readonly property int othersHeight: others.length ? Math.min(3, others.length) * 44 + column.spacing : 0
    readonly property var speaker: Pipewire.defaultAudioSink
    signal closeRequested()
    signal outputsRequested()
    implicitHeight: column.implicitHeight + 32

    function formatTime(s) {
        const t = Math.max(0, Math.floor(s))
        return Math.floor(t / 60) + ":" + String(t % 60).padStart(2, "0")
    }

    property bool watching: false
    function syncWatch() {
        if (watching === opened) return
        watching = opened
        MprisState.watchPosition(watching)
    }
    onOpenedChanged: syncWatch()
    Component.onCompleted: syncWatch()
    Component.onDestruction: if (watching) MprisState.watchPosition(false)

    component Slider: Item {
        id: slider
        property real value: 0
        readonly property real trackHeight: 4
        signal moved(real value)
        height: 16
        function padStep(dx) { moved(Math.max(0, Math.min(1, value + dx * .05))) }
        function moveTo(x) {
            moved(Math.min(Math.max(x / area.width, 0), 1))
        }

        Rectangle {
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            height: slider.trackHeight
            radius: height / 2
            color: Qt.rgba(1, 1, 1, 0.25)
        }
        Rectangle {
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(slider.trackHeight, slider.value * parent.width)
            height: slider.trackHeight
            radius: height / 2
            color: "#fff"
        }
        Rectangle {
            width: 12
            height: 12
            radius: 6
            color: Theme.ink(parent, false)
            visible: area.pressed
            anchors.verticalCenter: parent.verticalCenter
            x: Math.min(Math.max(slider.value * parent.width - width / 2, 0), parent.width - width)
        }
        MouseArea {
            id: area
            anchors.fill: parent
            anchors.topMargin: -8
            anchors.bottomMargin: -8
            onPressed: mouse => slider.moveTo(mouse.x)
            onPositionChanged: mouse => { if (pressed) slider.moveTo(mouse.x) }
        }
    }

    component Transport: CFVI {
        id: transport
        signal activated()
        color: "#fff"
        anchors.verticalCenter: parent?.verticalCenter
        width: 30
        height: 26
        MouseArea {
            anchors.fill: parent
            anchors.margins: -10
            onClicked: padActivate()
            function padActivate() { transport.activated() }
        }
    }

    MouseArea {
        anchors.fill: parent
        preventStealing: true
        onClicked: root.closeRequested()
    }

    Column {
        id: column
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.margins: 16
        spacing: 14

        CFClippingRect {
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - root.othersHeight
            height: width
            radius: 20
            color: Qt.rgba(1, 1, 1, 0.18)

            Image {
                anchors.fill: parent
                source: root.art
                fillMode: Image.PreserveAspectCrop
                visible: root.art !== ""
            }
            CFText {
                anchors.centerIn: parent
                text: I18n.tr("♪")
                font.pixelSize: 44
                gray: true
                visible: root.art === ""
            }
        }

        Column {
            width: parent.width
            spacing: 2
            CFText {
                width: parent.width
                text: root.title
                font.pixelSize: 16
                font.weight: Font.Bold
                elide: Text.ElideRight
            }
            CFText {
                width: parent.width
                text: MprisState.trackArtist
                font.pixelSize: 12
                gray: true
                elide: Text.ElideRight
            }
        }

        Column {
            width: parent.width
            spacing: 4

            Slider {
                width: parent.width
                value: root.length > 0 ? root.position / root.length : 0
                onMoved: value => MprisState.seek(value * root.length)
            }

            Item {
                width: parent.width
                height: 14
                CFText {
                    anchors.left: parent.left
                    text: root.formatTime(root.position)
                    font.pixelSize: 10
                    gray: true
                }
                CFText {
                    anchors.right: parent.right
                    text: root.length > 0 ? root.formatTime(root.length) : ""
                    font.pixelSize: 10
                    gray: true
                }
            }
        }

        Item {
            width: parent.width
            height: 44

            Row {
                anchors.centerIn: parent
                spacing: 42
                Transport {
                    icon: "music/backward.svg"
                    onActivated: MprisState.previous()
                }
                Transport {
                    width: 40
                    height: 40
                    icon: MprisState.isPlaying ? "music/pause.svg" : "music/play.svg"
                    onActivated: MprisState.togglePlaying()
                }
                Transport {
                    icon: "music/forward.svg"
                    onActivated: MprisState.next()
                }
            }
        }

        Item {
            width: parent.width
            height: 24

            SoundLevelIcon {
                anchors.left: parent.left
                anchors.verticalCenter: parent.verticalCenter
                quiet: true
                size: 12
            }
            Slider {
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 22
                anchors.rightMargin: 22
                value: root.speaker ? root.speaker.audio.volume : 0
                onMoved: value => { if (root.speaker?.audio) root.speaker.audio.volume = value }
            }
            SoundLevelIcon {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                quiet: false
                size: 16
            }
        }

        Item {
            width: parent.width
            height: output.height

            Rectangle {
                id: output
                anchors.horizontalCenter: parent.horizontalCenter
                width: outputName.implicitWidth + 28
                height: 30
                radius: 15
                color: Qt.rgba(1, 1, 1, 0.10)

                Row {
                    id: outputName
                    anchors.centerIn: parent
                    spacing: 6
                    CFVI {
                        color: "#fff"
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "bluetooth/bluetooth.svg"
                        size: 12
                    }
                    CFText {
                        anchors.verticalCenter: parent.verticalCenter
                        text: root.speaker?.description || I18n.tr("Sortie audio")
                        font.pixelSize: 11
                        font.weight: Font.Bold
                        elide: Text.ElideRight
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: padActivate()
                    function padActivate() { root.outputsRequested() }
                }
            }
        }

        ListView {
            objectName: "player-sessions"
            width: parent.width
            height: root.othersHeight - column.spacing
            visible: root.others.length > 0
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.others
            delegate: Item {
                id: session
                required property var modelData
                objectName: "player-session"
                width: ListView.view.width
                height: 44

                MouseArea {
                    anchors.fill: parent
                    onClicked: padActivate()
                    function padActivate() { MprisState.selectPlayer(session.modelData) }
                }
                Image {
                    id: sessionIcon
                    anchors.verticalCenter: parent.verticalCenter
                    width: 30
                    height: 30
                    source: MprisState.applicationArtFor(session.modelData)
                    sourceSize: Qt.size(60, 60)
                    fillMode: Image.PreserveAspectFit
                    asynchronous: true
                }
                Column {
                    anchors.left: sessionIcon.right
                    anchors.leftMargin: 10
                    anchors.right: sessionButton.left
                    anchors.rightMargin: 10
                    anchors.verticalCenter: parent.verticalCenter
                    CFText {
                        width: parent.width
                        text: session.modelData?.trackTitle || session.modelData?.identity || ""
                        textFormat: Text.PlainText
                        font.pixelSize: 13
                        font.weight: Font.DemiBold
                        elide: Text.ElideRight
                    }
                    CFText {
                        width: parent.width
                        text: session.modelData?.trackArtist || (session.modelData?.trackTitle ? session.modelData.identity : "")
                        textFormat: Text.PlainText
                        visible: text !== ""
                        font.pixelSize: 11
                        gray: true
                        elide: Text.ElideRight
                    }
                }
                Transport {
                    id: sessionButton
                    objectName: "player-session-play"
                    anchors.right: parent.right
                    width: 20
                    height: 20
                    icon: session.modelData?.isPlaying ? "music/pause.svg" : "music/play.svg"
                    onActivated: session.modelData?.togglePlaying()
                }
            }
        }
    }
}
