import QtQuick
import QtQuick.Effects
import qs.components.glass
import qs.services

// The wallpaper of this screen out of focus and darker. It is blurred once, at a quarter of its size.
Item {
    id: root
    required property string output
    readonly property bool plain: SettingsPreferences.accessibility.reduceTransparency
    readonly property string picture: {
        const path = WallpaperSettings.pictureFor(output) || GlassWallpaper.stillPath
        return WallpaperSettings.isVideo(path) || !path.startsWith("/") ? "" : path
    }
    clip: true
    Rectangle { anchors.fill: parent; color: "#26262a" }
    component Picture: Image {
        source: root.picture && !root.plain ? "file://" + root.picture : ""
        sourceSize.width: 640
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
    }
    // The blur looks beyond the edges of the screen, where a wider copy of the picture goes on.
    readonly property int beyond: 26
    Item {
        id: scene
        width: Math.ceil(root.width / 4) + 2 * root.beyond
        height: Math.ceil(root.height / 4) + 2 * root.beyond
        visible: false
        layer.enabled: !root.plain
        Picture { anchors.fill: parent }
        Picture { anchors { fill: parent; margins: root.beyond } }
        AnimatedBackdrop {
            anchors.fill: parent
            path: root.plain ? "" : WallpaperSettings.videoFor(root.output) || (GlassWallpaper.videoActive ? ShellConfig.options.wallpaper.videoPath : "")
            visible: hasFrame
        }
    }
    MultiEffect {
        visible: !root.plain
        source: scene
        x: -4 * root.beyond
        y: -4 * root.beyond
        width: scene.width
        height: scene.height
        scale: 4
        transformOrigin: Item.TopLeft
        layer.enabled: true
        layer.smooth: true
        autoPaddingEnabled: false
        blurEnabled: true
        blur: 1
        blurMax: 34
        saturation: .2
    }
    Rectangle { anchors.fill: parent; visible: !root.plain; color: "black"; opacity: .25 }
}
