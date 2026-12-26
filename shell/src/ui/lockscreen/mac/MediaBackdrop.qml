pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import QtMultimedia

// The lock scene owns the visible artwork. The player consumes a separate,
// half-resolution copy of that scene, including the ordinary wallpaper.
Item {
    id: background
    required property Item scene
    required property Image previous
    required property Image current
    required property real blend
    required property real expansion
    required property string clip
    required property bool presenting
    readonly property alias texture: blurred
    readonly property bool moving: expansion > 0.01 && clip.length > 0
    readonly property size resolution: Qt.size(Math.max(1, Math.round(width / 2)),
                                               Math.max(1, Math.round(height / 2)))

    component Photo: MultiEffect {
        required property Image cover
        anchors.fill: parent
        visible: opacity > 0.003 && cover.status === Image.Ready
        source: cover
        scale: 1.25
        brightness: -0.16
        saturation: 0.25
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 1
        blurMax: 64
    }

    Rectangle {
        parent: background.scene
        anchors.fill: parent
        color: "#0c0c10"
        opacity: Math.max(0, Math.min(1, background.expansion))
        visible: opacity > 0.003

        Loader {
            anchors.fill: parent
            active: parent.visible
            sourceComponent: background.moving ? footage : photos
        }
    }

    Component {
        id: photos
        Item {
            Photo {
                cover: background.previous
                opacity: background.blend < 1 ? 1 : 0
            }
            Photo {
                cover: background.current
                opacity: background.blend
            }
        }
    }

    Component {
        id: footage
        Item {
            MediaPlayer {
                source: "file://" + background.clip
                videoOutput: screen
                loops: MediaPlayer.Infinite
                autoPlay: true
            }
            VideoOutput {
                id: screen
                anchors.fill: parent
                fillMode: VideoOutput.PreserveAspectCrop
            }
            MultiEffect {
                source: screen
                anchors.fill: parent
                brightness: -0.15
                saturation: 0.35
                scale: 1.15
                blurEnabled: true
                blur: 0.55
                blurMax: 48
            }
        }
    }

    ShaderEffectSource {
        id: snapshot
        visible: false
        sourceItem: background.scene
        textureSize: background.resolution
        live: !background.moving
        Timer {
            interval: 83
            repeat: true
            running: background.moving && background.presenting
            onTriggered: snapshot.scheduleUpdate()
        }
    }
    MultiEffect {
        id: softFocus
        width: background.resolution.width
        height: background.resolution.height
        visible: false
        source: snapshot
        autoPaddingEnabled: false
        blur: 0.35
        blurMax: 32
        blurEnabled: true
    }
    ShaderEffectSource {
        id: blurred
        visible: false
        sourceItem: softFocus
        mipmap: true
    }
}
