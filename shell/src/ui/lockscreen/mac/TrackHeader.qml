pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Effects

// The labels follow the card's scale. The cover moves in the lock scene so
// it can expand beyond the card without inheriting the drag compression.
Item {
    id: header
    required property Item card
    required property AlbumTransition album
    required property var player
    required property string family
    required property real unit
    required property real expansion
    required property bool centered
    required property real pattern
    signal toggleArtwork()

    readonly property real inset: 16 * unit
    readonly property real edge: 18 * unit
    readonly property real thumb: 58 * unit
    readonly property real timelineY: between(88 * unit, labels.y + labels.height + 10 * unit)
    readonly property real captionStart: inset + thumb + 13 * unit
    readonly property real captionTop: inset + (thumb - labels.height) / 2
    width: card.width
    height: card.height

    function between(compact, expanded) {
        return compact + (expanded - compact) * expansion
    }

    component Label: MorphText {
        width: labels.width
        font.family: header.family
        horizontalAlignment: header.centered ? Text.AlignHCenter : Text.AlignLeft
        animateWidth: false
        elide: Text.ElideRight
    }
    Column {
        id: labels
        x: header.between(header.captionStart, header.edge)
        y: header.between(header.captionTop, header.inset)
        width: header.width - x - header.edge
        spacing: 2 * header.unit
        Label {
            text: header.player?.trackTitle || ""
            font.pixelSize: header.unit * 15
            font.weight: Font.DemiBold
        }
        Label {
            text: header.player?.trackArtist || header.player?.identity || ""
            color: Qt.rgba(1, 1, 1, 0.66)
            font.pixelSize: header.unit * 13
        }
    }

    component CoverTexture: ShaderEffectSource {
        visible: false
        mipmap: true
        smooth: true
    }
    Item {
        id: tile
        parent: header.card.parent
        readonly property real rounding: header.between(header.unit * 11, header.unit * 28)
        readonly property bool decoded: header.album.front.status === Image.Ready
        x: header.between(header.card.x + header.inset, header.card.x)
        y: header.between(header.card.y + header.inset, header.card.y - header.width - 24 * header.unit)
        width: header.between(header.thumb, header.width)
        height: width
        z: header.card.z + 1
        opacity: header.card.opacity
        visible: header.card.visible

        RectangularShadow {
            anchors.fill: tile
            offset.y: header.unit * 14
            blur: header.unit * 40
            radius: tile.rounding
            opacity: Math.min(1, Math.max(0, header.expansion))
            color: Qt.rgba(0, 0, 0, 0.55)
        }
        Rectangle {
            anchors.fill: tile
            color: Qt.rgba(1, 1, 1, 0.12)
            radius: tile.rounding
        }
        Loader {
            anchors.centerIn: tile
            active: !tile.decoded
            sourceComponent: Glyph {
                width: 24 * header.unit
                height: width
                kind: "note"
                color: Qt.rgba(1, 1, 1, 0.6)
            }
        }
        CoverTexture { id: previous; sourceItem: header.album.back }
        CoverTexture { id: current; sourceItem: header.album.front }
        ShaderEffect {
            anchors.fill: tile
            visible: !!header.album.url
            opacity: tile.decoded ? 1 : 0
            Behavior on opacity {
                NumberAnimation { easing.type: Easing.OutQuint; duration: 400 }
            }
            fragmentShader: Qt.resolvedUrl("burn.frag.qsb")
            property variant oldTex: previous
            property variant newTex: current
            property real seed: header.pattern
            property real progress: header.album.dissolve
            property real radius: tile.rounding
            property vector2d itemSize: Qt.vector2d(width, height)
        }
        Rectangle {
            anchors.fill: tile
            color: "transparent"
            radius: tile.rounding
            border.color: Qt.rgba(1, 1, 1, 0.14)
            border.width: 1
        }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
        TapHandler { onTapped: header.toggleArtwork() }
    }
}
