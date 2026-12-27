import QtQuick
import qs.components
import qs.services

Item {
    id: root

    function opaqueColor(value) {
        if (!value) return null
        try {
            const color = Qt.color(value)
            return color.a === 1 ? color : null
        } catch (error) {
            return null
        }
    }

    // Match the App Store's wallpaper tint and contrast for white text.
    readonly property color tint: {
        const palette = AppearanceState.palette[Theme.isLight ? "light" : "dark"]
        let c = opaqueColor(palette?.primary) || opaqueColor(ShellConfig.options.appearance.accentOverride) || Qt.color("#5363c4")
        while (ConnectionIconContrast.luminance(c) > 0.18)
            c = Qt.rgba(c.r * 0.97, c.g * 0.97, c.b * 0.97, 1)
        return c
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(root.width, root.height)
        height: width
        radius: width / 2
        visible: photo.status !== Image.Ready
        gradient: Gradient {
            GradientStop { position: 0; color: root.tint }
            GradientStop { position: 1; color: Qt.rgba(root.tint.r * 0.78, root.tint.g * 0.78, root.tint.b * 0.78, 1) }
        }

        Text {
            anchors.centerIn: parent
            text: ProfileState.initial
            font.family: "SF Pro Display"
            font.pixelSize: Math.max(1, Math.round(parent.width * 0.45))
            font.weight: Font.DemiBold
            color: "white"
        }
    }

    ProfileAvatar {
        id: photo
        anchors.fill: parent
        source: ProfileState.avatarUrl
        visible: status === Image.Ready
    }
}
