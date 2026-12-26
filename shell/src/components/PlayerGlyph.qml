pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.impl as Controls

Item {
    id: glyph
    property string kind: "play"
    property color col: "white"

    // Use each PNG's ink rectangle, independent of its transparent padding.
    function transport(name, widthPx, heightPx, w, h) {
        const url = Qt.resolvedUrl("../island-shelf/icons/ai/" + name + "-bounded.png")
        // Decode once at a common size even when a button changes dimensions.
        return { url, crop: Qt.rect(0, 0, widthPx, heightPx), size: Qt.size(widthPx, heightPx), w, h }
    }
    function control(name, crop, w, h) {
        const url = Qt.resolvedUrl("../assets/icons/" + name + ".png")
        return { url, crop, size: Qt.size(96, 96), w, h }
    }
    readonly property var asset: {
        switch (kind) {
        case "play": return transport("play", 107, 128, .84, .86)
        case "pause": return transport("pause", 111, 128, .68, .84)
        case "next": return transport("forward", 128, 69, 1, .91)
        case "prev": return transport("backward", 128, 70, 1, .91)
        case "shuffle": return control("player/shuffle", Qt.rect(17, 16, 63, 64), .98, .88)
        case "repeat": return control("player/repeat", Qt.rect(12, 10, 72, 76), .86, .97)
        case "lyrics": return control("menu-actions/chat", Qt.rect(8, 8, 80, 80), .96, .92)
        default: return null
        }
    }

    Loader {
        anchors.fill: parent
        active: glyph.asset !== null
        sourceComponent: Item {
            Controls.IconImage {
                id: icon
                readonly property var spec: glyph.asset
                width: spec ? spec.crop.width : 0
                height: spec ? spec.crop.height : 0
                x: glyph.width * (glyph.kind === "play" ? .53 : .5) - width / 2
                y: (glyph.height - height) / 2
                source: spec ? spec.url : ""
                sourceClipRect: spec ? spec.crop : Qt.rect(0, 0, 0, 0)
                sourceSize: spec ? spec.size : Qt.size(0, 0)
                transform: Scale {
                    origin.x: icon.width / 2
                    origin.y: icon.height / 2
                    xScale: icon.spec ? glyph.width * icon.spec.w / icon.width : 1
                    yScale: icon.spec ? glyph.height * icon.spec.h / icon.height : 1
                }
                mipmap: true
                color: glyph.col
            }
        }
    }
}
