import QtQuick
import QtQuick.Controls.impl as Controls
import Quickshell
import qs.services

Item {
    id: ls
    anchors.fill: parent

    required property Item sceneParent
    required property Item clock
    required property Item login
    property bool isPrimary: true
    property bool shown: true
    property bool leaving: false
    readonly property real u: Math.max(0.85, Math.min(1, height / 900))
    readonly property string fam: "SF Pro Text"

    property bool showArtwork: false
    property bool showText: false
    property bool useBackdrop: true

    MediaBackdrop {
        id: backdrop
        anchors.fill: parent
        scene: ls.sceneParent
        previous: covers.back
        current: covers.front
        blend: covers.backdrop
        expansion: ls.useBackdrop ? ls.artT : 0
        clip: ls.canvasVideo
        presenting: ls.shown && !ls.leaving
    }

    property string rejectedCover:""
    readonly property string requestedCover:MprisState.artworkFor(ls.displayPlayer)
    onRequestedCoverChanged:rejectedCover=""
    readonly property string coverUrl:requestedCover===rejectedCover ? MprisState.applicationArtFor(ls.displayPlayer):requestedCover
    AlbumTransition {
        id: covers
        url: ls.coverUrl
        primary: ls.isPrimary
        onRejected: address => {
            if (address === ls.requestedCover) ls.rejectedCover = address
        }
    }
    readonly property Item coverNew: covers.front
    readonly property Item coverOld: covers.back
    readonly property real coverProg: covers.dissolve
    readonly property real bgProg: covers.backdrop

    readonly property var player: {
        if (MprisState.activePlayer?.trackTitle) return MprisState.activePlayer
        const available = MprisState.players
        return available.find(entry => entry.isPlaying) || available.find(entry => entry.trackTitle) || null
    }
    readonly property bool hasMedia: !!player?.trackTitle
    // Keep the previous track during the exit animation when MPRIS disappears.
    property var displayPlayer: null
    Binding on displayPlayer {
        when: !!ls.player
        value: ls.player
        restoreMode: Binding.RestoreNone
    }

    function toggleCaptions() {
        showText = !showText
        showArtwork = showText
        if (lyricsMode && ["idle", "none"].includes(lyrStatus)) captions.request()
    }

    readonly property bool canExpand: hasMedia && isPrimary && !leaving
    readonly property bool artMode: canExpand && showArtwork
    readonly property bool lyricsMode: canExpand && showText

    component PanelMotion: NumberAnimation {
        duration: 650
        easing.type: Easing.OutQuint
    }
    property real artT: artMode ? 1 : 0
    property real lyrT: lyricsMode ? 1 : 0
    property real sideT: artMode && lyricsMode ? 1 : 0
    Behavior on artT { PanelMotion { id: artworkMotion } }
    Behavior on lyrT { PanelMotion { id: textMotion } }
    Behavior on sideT { PanelMotion { id: horizontalMotion } }
    readonly property real squash: Math.max(artT, lyrT)
    readonly property real sideGap: 32 * u
    readonly property real sideLyrW: Math.min(560 * u, width - media.width - sideGap - 96 * u)
    readonly property real lyricsH: Math.min(height * 0.42, 440 * u)
    MediaPlacement {
        id: media
        primary: ls.isPrimary
        shown: ls.shown
        presented: shown && ls.hasMedia && !ls.leaving
        onPresentedChanged: if (!presented) {
            ls.showArtwork = false
            ls.showText = false
        }
        unit: ls.u
        width: 372 * unit
        height: (150 - 12 * ls.artT) * unit
        x: (ls.width - width - ls.sideT * (ls.sideLyrW + ls.sideGap)) / 2
        resizing: artworkMotion.running || textMotion.running || horizontalMotion.running
        readonly property real coverSpace: (width + 24 * unit) * ls.artT
        readonly property real textSpace: atTop ? 0 : (ls.lyricsH + 24 * unit) * ls.lyrT * (1 - ls.sideT)
        upper: 0.075 * ls.height + ls.clock.height + 22 * unit + Math.max(coverSpace, textSpace)
        lower: ls.login.y - height - 26 * unit

        Glass {
            frame: ls
            src: backdrop.texture
            anchors.fill: media
            tint: 0.48
            shadowAmt: 0.55
            thickness: 26
            cornerR: media.unit * 28
        }

        HoverHandler { id: hover }
        Rectangle {
            readonly property real restingOpacity: hover.hovered ? 0.35 : 0
            opacity: media.dragging ? 0.7 : restingOpacity
            width: media.unit * 34
            height: media.unit * 4
            anchors.horizontalCenter: media.horizontalCenter
            y: media.unit * 6
            radius: height / 2
            color: "white"
            Behavior on opacity { NumberAnimation { duration: 220 } }
        }

        TrackHeader {
            id: header
            card: media
            album: covers
            player: ls.displayPlayer
            family: ls.fam
            unit: media.unit
            centered: ls.artMode
            expansion: ls.artT
            pattern: covers.seed
            onToggleArtwork: ls.showArtwork = !ls.showArtwork
        }

        PlaybackTimeline {
            id: scrub
            unit: ls.u
            family: ls.fam
            player: ls.displayPlayer
            tracking: ls.lyricsMode || ls.lyrT > 0.01
            x: header.edge
            width: media.width - 2 * header.edge
            y: header.timelineY
            height: 16 * ls.u
        }

        readonly property real controlsY: scrub.y + scrub.height + unit * 6
        PlaybackControls {
            unit: media.unit
            player: ls.displayPlayer
            anchors.horizontalCenter: media.horizontalCenter
            y: media.controlsY
        }
        MouseArea {
            id: captionsButton
            readonly property real padding: 4
            readonly property real unit: media.unit
            readonly property color ink: ls.showText ? "#1c1c1e" : "white"
            width: 32 * unit + 2 * padding
            height: 34 * unit + 2 * padding
            x: media.width - width - 16 * unit + padding
            y: media.controlsY - padding
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            opacity: ["none", "instrumental"].includes(ls.lyrStatus) ? 0.4 : 1
            onClicked: ls.toggleCaptions()
            Accessible.role: Accessible.Button
            Accessible.name: I18n.tr("Lyrics")
            Accessible.checkable: true
            Accessible.checked: ls.showText
            Accessible.onPressAction: ls.toggleCaptions()

            Rectangle {
                anchors.centerIn: captionsButton
                width: captionsButton.unit * 30
                height: width
                radius: width * 0.3
                readonly property real highlight: captionsButton.containsMouse ? 0.14 : 0
                color: Qt.rgba(1, 1, 1, ls.showText ? 0.92 : highlight)
                scale: captionsButton.pressed ? 0.88 : 1
                Behavior on scale {
                    NumberAnimation { easing.type: Easing.OutQuint; duration: 240 }
                }
                Behavior on color { ColorAnimation { duration: 220 } }

                Controls.IconImage {
                    anchors.centerIn: parent
                    width: 18.5 * captionsButton.unit
                    height: width
                    color: captionsButton.ink
                    source: "../../../assets/icons/widgets/chat_bubble_outline.png"
                    mipmap: true
                }
                Controls.IconImage {
                    anchors.centerIn: parent
                    anchors.verticalCenterOffset: -captionsButton.unit
                    width: 11 * captionsButton.unit
                    height: width
                    color: captionsButton.ink
                    source: "../../../assets/icons/widgets/format_quote.png"
                    mipmap: true
                }
            }
        }
    }

    ArtworkClip {
        id: artworkClip
        player: ls.player
    }
    readonly property string canvasVideo: artworkClip.path

    CaptionRequest {
        id: captions
        player: ls.isPrimary ? ls.player : null
    }
    property alias lyrLines: captions.lines
    property alias lyrStatus: captions.phase
    readonly property int lyrCur: lyrStatus === "synced" ? scrub.cueIndex(lyrLines) : -1

    CueSheet {
        unit: ls.u
        family: ls.fam
        lines: ls.lyrLines
        selected: ls.lyrCur
        status: ls.lyrStatus
        seekable: !!ls.displayPlayer?.canSeek
        onJump: seconds => scrub.seek(seconds)

        readonly property real margin: 24 * unit
        readonly property real afterPanel: media.y + media.height + margin
        readonly property real span: Math.min(ls.width - 80 * unit, 620 * unit)
        readonly property real available: ls.login.y - margin - afterPanel
        readonly property rect stacked: Qt.rect((ls.width - span) / 2,
            media.atTop ? afterPanel : media.y - ls.lyricsH - margin, span,
            media.atTop ? Math.max(140 * unit, Math.min(available, ls.lyricsH)) : ls.lyricsH)
        readonly property rect beside: Qt.rect(media.x + media.width + ls.sideGap,
            media.y - media.width - margin, ls.sideLyrW, media.width + margin + media.height)

        function interpolate(start, end) { return start + (end - start) * ls.sideT }
        x: interpolate(stacked.x, beside.x)
        y: interpolate(stacked.y, beside.y)
        width: interpolate(stacked.width, beside.width)
        height: interpolate(stacked.height, beside.height)
        visible: media.visible && ls.lyrT > 0.01
        opacity: media.opacity * Math.min(1, Math.max(0, ls.lyrT))
        z: media.z + 1
        transformOrigin: ls.artMode && ls.lyricsMode ? Item.Left : media.atTop ? Item.Top : Item.Bottom
        scale: 0.94 + ls.lyrT * 0.06
    }
}
