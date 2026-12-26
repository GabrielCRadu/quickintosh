import QtQuick
import Quickshell
import Quickshell.Services.Mpris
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
    readonly property string requestedCover:MprisState.artworkFor(media.pl)
    onRequestedCoverChanged:rejectedCover=""
    readonly property string coverUrl:requestedCover===rejectedCover ? MprisState.applicationArtFor(media.pl):requestedCover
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
        const available = Mpris.players.values
        return available.find(entry => entry.isPlaying) || available.find(entry => entry.trackTitle) || null
    }
    readonly property bool hasMedia: !!player?.trackTitle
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

        property var pl: null
        Connections { target: ls; function onPlayerChanged() { if (ls.player) media.pl = ls.player; } }
        Component.onCompleted: pl = ls.player

        Glass {
            anchors.fill: parent
            src: backdrop.texture; frame: ls
            cornerR: 28 * ls.u; thickness: 26; tint: 0.48; shadowAmt: 0.55
        }
        HoverHandler { id: mediaHover }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 6 * ls.u
            width: 34 * ls.u; height: 4 * ls.u; radius: height / 2
            color: "white"
            opacity: media.dragging ? 0.7 : (mediaHover.hovered ? 0.35 : 0)
            Behavior on opacity { NumberAnimation { duration: 220 } }
        }

        TrackHeader {
            id: header
            card: media
            album: covers
            player: media.pl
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
            player: media.pl
            tracking: ls.lyricsMode || ls.lyrT > 0.01
            x: header.edge
            width: media.width - 2 * header.edge
            y: header.timelineY
            height: 16 * ls.u
        }

        Item {
            id: lyrBtn
            x: media.width - 16 * ls.u - width
            y: scrub.y + scrub.height + 6 * ls.u
            width: 32 * ls.u; height: 34 * ls.u
            readonly property bool active: ls.showText
            opacity: ls.lyrStatus === "none" || ls.lyrStatus === "instrumental" ? 0.4 : 1
            Rectangle {
                anchors.centerIn: parent
                width: 30 * ls.u; height: width; radius: 9 * ls.u
                color: lyrBtn.active ? Qt.rgba(1, 1, 1, 0.92) : Qt.rgba(1, 1, 1, lyrMa.containsMouse ? 0.14 : 0)
                scale: lyrMa.pressed ? 0.88 : 1
                Behavior on color { ColorAnimation { duration: 220 } }
                Behavior on scale { NumberAnimation { duration: 240; easing.type: Easing.OutQuint } }
                Canvas {
                    id: quoteIcon
                    anchors.centerIn: parent
                    width: 18 * ls.u; height: width
                    property color ink: lyrBtn.active ? "#1c1c1e" : "white"
                    onInkChanged: requestPaint()
                    onWidthChanged: requestPaint()
                    onPaint: {
                        var c = getContext("2d"); c.reset();
                        var s = width / 18; c.scale(s, s);
                        c.fillStyle = ink; c.strokeStyle = ink; c.lineWidth = 1.5; c.lineJoin = "round";
                        c.beginPath();
                        c.moveTo(4.5, 2.5); c.lineTo(13.5, 2.5); c.arcTo(16, 2.5, 16, 5, 2.5); c.lineTo(16, 10.5); c.arcTo(16, 13, 13.5, 13, 2.5);
                        c.lineTo(8, 13); c.lineTo(4.6, 15.8); c.lineTo(4.6, 13); c.arcTo(2, 13, 2, 10.5, 2.5); c.lineTo(2, 5); c.arcTo(2, 2.5, 4.5, 2.5, 2.5);
                        c.closePath(); c.stroke();
                        function q(x) { c.beginPath(); c.arc(x, 7, 1.35, 0, Math.PI * 2); c.fill(); c.beginPath(); c.moveTo(x + 1.2, 7); c.quadraticCurveTo(x + 1.3, 9.6, x - 0.6, 10.4); c.stroke(); }
                        q(6.6); q(10.8);
                    }
                }
            }
            MouseArea {
                id: lyrMa
                anchors.fill: parent; anchors.margins: -4
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    const opening = !ls.showText
                    ls.showArtwork = opening
                    ls.showText = opening
                    if (ls.lyricsMode && (ls.lyrStatus === "idle" || ls.lyrStatus === "none")) captions.request()
                }
            }
        }

        PlaybackControls {
            anchors.horizontalCenter: parent.horizontalCenter
            y: lyrBtn.y
            unit: ls.u
            player: media.pl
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
        seekable: !!media.pl?.canSeek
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
