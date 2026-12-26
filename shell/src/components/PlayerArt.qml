pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects
import qs.services

Item {
    id: cover
    property alias source: photo.source
    property real r: 7
    readonly property bool hasPhoto: photo.status === Image.Ready

    Rectangle {
        id: crop
        anchors.fill: parent
        visible: false
        radius: cover.r
        layer.enabled: true
    }

    Image {
        id: photo
        anchors.fill: parent
        visible: cover.hasPhoto
        asynchronous: true
        fillMode: Image.PreserveAspectCrop
        sourceSize: Qt.size(400, 400)
        layer.enabled: visible
        layer.effect: CropEffect {}
    }

    component CropEffect: MultiEffect {
        maskSource: crop
        maskEnabled: true
    }

    Loader {
        anchors.fill: parent
        active: !cover.hasPhoto
        sourceComponent: Rectangle {
            gradient: Gradient {
                GradientStop { position: 0; color: "#3b3b40" }
                GradientStop { position: 1; color: "#27272b" }
            }
            layer.enabled: true
            layer.effect: CropEffect {}

            // Match the optical centre and ink bounds of the three widget sizes.
            Item {
                width: parent.width * 0.576
                height: parent.height * 0.685
                anchors.centerIn: parent
                anchors.horizontalCenterOffset: -parent.width * 0.021
                anchors.verticalCenterOffset: -parent.height * 0.006
                component Note: Image {
                    anchors.fill: parent
                    source: Qt.resolvedUrl("../island-shelf/icons/review/music.png")
                    mipmap: true
                }

                Note {
                    id: stencil
                    layer.smooth: true
                    layer.textureSize: Qt.size(256, 256)
                    visible: false
                    layer.enabled: true
                }
                Note { opacity: 0.51 }
                Note {
                    anchors.leftMargin: cover.width * 0.016
                    anchors.rightMargin: -anchors.leftMargin
                    anchors.topMargin: cover.width * 0.003
                    anchors.bottomMargin: -anchors.topMargin
                }
                layer.enabled: true
                layer.smooth: true
                layer.textureSize: Qt.size(256, 256)
                layer.effect: MultiEffect {
                    autoPaddingEnabled: false
                    colorization: 1
                    colorizationColor: "#e5e5ea"
                    maskEnabled: true
                    maskSource: stencil
                    shadowEnabled: RenderingState.shadows
                    shadowOpacity: 0.28
                    shadowVerticalOffset: cover.height / 128
                    shadowBlur: 0.24
                }
            }
        }
    }

    Rectangle {
        anchors.fill: parent
        radius: cover.r
        color: "transparent"
        border.color: Qt.rgba(1, 1, 1, 0.14)
        border.width: 1
    }
}
