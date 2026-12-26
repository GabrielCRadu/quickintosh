pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import qs.services

Item {
    id: sheet
    required property real unit
    required property string family
    required property var lines
    required property int selected
    required property string status
    required property bool seekable
    signal jump(real seconds)

    readonly property bool timed: status === "synced"
    readonly property Item anchorLine: selected >= 0 && selected < rows.count ? rows.itemAt(selected) : null
    readonly property real lineShift: height * 0.30 - (anchorLine?.y ?? 0) - scroll
    property real scroll: 0

    clip: true
    Behavior on scroll {
        NumberAnimation { easing.type: Easing.OutQuint; duration: 260 }
    }
    Timer {
        id: follow
        interval: 3500
        onTriggered: if (sheet.timed) sheet.scroll = 0
    }
    WheelHandler {
        onWheel: event => {
            sheet.scroll = Math.max(-200 * sheet.unit, sheet.scroll - 0.6 * event.angleDelta.y)
            follow.restart()
        }
    }

    component PauseMark: Row {
        id: dots
        required property bool highlighted
        spacing: sheet.unit * 9
        Repeater {
            model: 3
            delegate: Rectangle {
                required property int index
                width: sheet.unit * 11
                height: width
                radius: width / 2
                color: "white"
                opacity: dots.highlighted ? 0.95 : 0.35
                SequentialAnimation on scale {
                    running: dots.highlighted
                    paused: running && !RenderingState.ambientAnimations
                    loops: Animation.Infinite
                    PauseAnimation { duration: 160 * index }
                    NumberAnimation { duration: 520; from: 0.7; to: 1.15; easing.type: Easing.InOutSine }
                    NumberAnimation { duration: 520; from: 1.15; to: 0.7; easing.type: Easing.InOutSine }
                }
            }
        }
    }

    component Cue: Item {
        id: line
        required property int index
        required property var modelData
        readonly property bool focusLine: sheet.timed && sheet.selected === index
        readonly property int offset: sheet.selected < 0 ? 0 : index - sheet.selected
        readonly property int distance: Math.abs(offset)
        readonly property real rowTop: y + travel.y
        readonly property bool interactive: sheet.timed && rowTop < sheet.height * 0.74
                                            && rowTop + height > sheet.height * 0.20
        width: column.width
        height: modelData.text ? caption.implicitHeight : sheet.unit * 34
        opacity: !sheet.timed ? 0.9 : focusLine ? 1 : distance === 1 ? 0.42 : 0.26
        Behavior on opacity { NumberAnimation { duration: 380 } }
        transform: Translate {
            id: travel
            y: sheet.lineShift
            Behavior on y {
                NumberAnimation {
                    duration: 500 + 20 * Math.min(8, Math.max(line.offset, 0))
                    easing.type: Easing.OutQuint
                }
            }
        }
        Text {
            id: caption
            width: line.width
            text: line.modelData.text
            visible: text.length > 0
            color: "white"
            wrapMode: Text.WordWrap
            lineHeight: 1.08
            font {
                family: sheet.family
                weight: Font.Bold
                pixelSize: sheet.unit * 31
            }
            transformOrigin: Item.Left
            scale: sheet.timed && !line.focusLine ? 0.965 : 1
            Behavior on scale { NumberAnimation { easing.type: Easing.OutQuint; duration: 420 } }
            layer.enabled: sheet.timed && !line.focusLine && line.distance <= 6
            layer.effect: MultiEffect {
                blurEnabled: true
                blur: Math.min(line.distance * 0.14, 0.55)
                blurMax: 16
            }
        }
        Loader {
            anchors.verticalCenter: parent.verticalCenter
            active: !line.modelData.text
            sourceComponent: PauseMark { highlighted: line.focusLine }
        }
        HoverHandler { enabled: line.interactive; cursorShape: Qt.PointingHandCursor }
        TapHandler {
            enabled: line.interactive && sheet.seekable
            onTapped: {
                sheet.jump(line.modelData.t)
                sheet.scroll = 0
            }
        }
    }

    Item {
        anchors.fill: parent
        clip: true
        layer.enabled: true
        layer.effect: ShaderEffect {
            property real fadeTop: 0.24
            property real fadeBottom: 0.30
            fragmentShader: Qt.resolvedUrl("fade.frag.qsb")
        }
        Column {
            id: column
            width: parent.width
            spacing: sheet.unit * 20
            Repeater {
                id: rows
                model: sheet.lines
                delegate: Cue {}
            }
        }
    }
    MorphText {
        anchors.centerIn: parent
        horizontalAlignment: Text.AlignHCenter
        visible: ["none", "loading", "instrumental", "offline"].includes(sheet.status)
        text: {
            switch (sheet.status) {
            case "loading": return I18n.tr("Loading lyrics…")
            case "instrumental": return I18n.tr("Instrumental")
            case "offline": return "Lyrics are unavailable right now"
            default: return "No lyrics for this song"
            }
        }
        color: Qt.rgba(1, 1, 1, 0.55)
        font {
            family: sheet.family
            weight: Font.DemiBold
            pixelSize: sheet.unit * 20
        }
    }
}
