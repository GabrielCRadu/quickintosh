pragma ComponentBehavior: Bound
import QtQuick
import QtMultimedia
import Quickintosh.Render

Item {
    id: backdrop
    required property QtObject session
    required property string monitor
    required property real pixelRatio
    required property bool reduceMotion

    opacity: 0
    Behavior on opacity {
        NumberAnimation {
            easing.type: Easing.OutCubic
            duration: backdrop.reduceMotion ? 1 : 200
        }
    }

    // Once either source is usable, keep the poster visible during video interruptions.
    readonly property bool playable: session?.videoReady ?? false
    readonly property bool ready: playable || poster.status === Image.Ready
    onReadyChanged: if (ready) opacity = 1
    Component.onCompleted: if (ready) opacity = 1

    Image {
        id: poster
        anchors.fill: parent
        source: backdrop.session?.wallpaperSource ?? ""
        sourceSize: Qt.size(backdrop.width * backdrop.pixelRatio, backdrop.height * backdrop.pixelRatio)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        scale: backdrop.reduceMotion ? 1 : 1.04
        Behavior on scale {
            NumberAnimation {
                easing.type: Easing.OutCubic
                duration: backdrop.reduceMotion ? 1 : 900
            }
        }
        Component.onCompleted: scale = 1
    }

    VideoOutput {
        id: video
        anchors.fill: parent
        visible: backdrop.playable
        fillMode: VideoOutput.PreserveAspectCrop
        scale: poster.scale

        // A registration belongs to both a session and a monitor. Release the
        // original pair even when a binding now points at a different session.
        property QtObject owner: null
        property string registeredName: ""
        property bool mounted: false

        function release() {
            if (owner) owner.unregisterVideoOutput(registeredName, video)
            owner = null
            registeredName = ""
        }

        function sync() {
            if (!mounted) return
            const next = backdrop.session
            const name = backdrop.monitor
            if (owner === next && registeredName === name) return
            release()
            if (!next || !name) return
            owner = next
            registeredName = name
            next.registerVideoOutput(name, video)
        }

        Component.onCompleted: {
            mounted = true
            sync()
        }
        Component.onDestruction: {
            mounted = false
            release()
        }
    }

    Connections {
        target: backdrop
        function onSessionChanged() { video.sync() }
        function onMonitorChanged() { video.sync() }
    }

    VideoFrameRelay {
        destination: video.videoSink
        source: backdrop.session?.primaryVideoOutput === video ? null : (backdrop.session?.videoSink ?? null)
    }

    // The shade retains MacLock's contrast profile for the clock and login controls.
    Rectangle {
        id: shade
        anchors.fill: parent
        readonly property color clockShadow: Qt.rgba(0, 0, 0, 0.22)
        readonly property color loginShadow: Qt.rgba(0, 0, 0, 0.30)
        gradient: Gradient {
            GradientStop { position: 0; color: shade.clockShadow }
            GradientStop { position: 0.35; color: "transparent" }
            GradientStop { position: 0.72; color: "transparent" }
            GradientStop { position: 1; color: shade.loginShadow }
        }
    }
}
