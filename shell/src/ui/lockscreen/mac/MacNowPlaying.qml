import "../../../island-shelf/LyricsTiming.js" as Timing
import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Io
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
    readonly property string famDisplay: "SF Pro Display"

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
    readonly property real coverSeed: covers.seed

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

        Item {
            id: art
            parent: ls
            z: media.z + 1
            visible: media.visible
            opacity: media.opacity
            readonly property real r: (11 * ls.u) + ((28 * ls.u) - (11 * ls.u)) * ls.artT
            x: (media.x + 16 * ls.u) + ((media.x) - (media.x + 16 * ls.u)) * ls.artT
            y: (media.y + 16 * ls.u) + ((media.y - media.width - 24 * ls.u) - (media.y + 16 * ls.u)) * ls.artT
            width: (58 * ls.u) + ((media.width) - (58 * ls.u)) * ls.artT
            height: width
            RectangularShadow {
                anchors.fill: parent
                radius: art.r
                blur: 40 * ls.u; spread: 0
                offset.y: 14 * ls.u
                color: Qt.rgba(0, 0, 0, 0.55)
                opacity: Math.max(0, Math.min(1, ls.artT))
            }
            Rectangle { anchors.fill: parent; radius: art.r; color: Qt.rgba(1, 1, 1, 0.12) }
            TapHandler {
                onTapped: {
                    ls.showArtwork = !ls.showArtwork
                }
            }
            HoverHandler { cursorShape: Qt.PointingHandCursor }
            Glyph {
                visible: artImg.status !== Image.Ready
                anchors.centerIn: parent; width: 24 * ls.u; height: 24 * ls.u
                kind: "note"; color: Qt.rgba(1, 1, 1, 0.6)
            }
            ShaderEffectSource { id: covOldSrc; sourceItem: ls.coverOld; visible: false; smooth: true; mipmap: true }
            ShaderEffectSource { id: covNewSrc; sourceItem: ls.coverNew; visible: false; smooth: true; mipmap: true }
            ShaderEffect {
                id: artImg
                anchors.fill: parent
                readonly property int status: ls.coverNew.status
                visible: ls.coverUrl !== ""
                opacity: ls.coverNew.status === Image.Ready ? 1 : 0
                Behavior on opacity { NumberAnimation { duration: 400; easing.type: Easing.OutQuint } }
                fragmentShader: Qt.resolvedUrl("burn.frag.qsb")
                property variant oldTex: covOldSrc
                property variant newTex: covNewSrc
                property real progress: ls.coverProg
                property vector2d itemSize: Qt.vector2d(width, height)
                property real radius: art.r
                property real seed: ls.coverSeed
            }
            Rectangle {
                anchors.fill: parent; radius: art.r; color: "transparent"
                border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.14)
            }
        }

        Column {
            id: txtCol
            x: (87 * ls.u) + ((18 * ls.u) - (87 * ls.u)) * ls.artT
            y: (16 * ls.u + (58 * ls.u - height) / 2) + ((16 * ls.u) - (16 * ls.u + (58 * ls.u - height) / 2)) * ls.artT
            width: media.width - x - 18 * ls.u
            spacing: 2 * ls.u
            MorphText {
                width: parent.width; elide: Text.ElideRight
                text: media.pl ? (media.pl.trackTitle || "") : ""
                horizontalAlignment: ls.artMode ? Text.AlignHCenter : Text.AlignLeft
                color: "white"; font.family: ls.fam; font.pixelSize: 15 * ls.u; font.weight: Font.DemiBold; animateWidth: false
            }
            MorphText {
                width: parent.width; elide: Text.ElideRight
                text: media.pl ? (media.pl.trackArtist || media.pl.identity || "") : ""
                horizontalAlignment: ls.artMode ? Text.AlignHCenter : Text.AlignLeft
                color: Qt.rgba(1, 1, 1, 0.66); font.family: ls.fam; font.pixelSize: 13 * ls.u; animateWidth: false
            }
        }

        PlaybackTimeline {
            id: scrub
            unit: ls.u
            family: ls.fam
            player: media.pl
            tracking: ls.lyricsMode || ls.lyrT > 0.01
            x: 18 * ls.u; width: parent.width - 36 * ls.u
            y: (88 * ls.u) + ((txtCol.y + txtCol.height + 10 * ls.u) - (88 * ls.u)) * ls.artT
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
                    if (ls.lyricsMode && (ls.lyrStatus === "idle" || ls.lyrStatus === "none")) ls.fetchLyrics();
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
    onTrackKeyChanged: {
        lyrRetry.stop()
        lyrFetchDelay.restart()
    }

    property var lyrLines: []
    property string lyrStatus: "idle"
    readonly property string trackKey: media.pl ? (media.pl.trackArtist || "") + "\u0001" + (media.pl.trackTitle || "") : ""
    Timer { id: lyrFetchDelay; interval: 400; onTriggered: { ls.lyrTries = 0; ls.fetchLyrics(); } }
    property int lyrTries: 0
    Timer { id: lyrRetry; interval: 12000; onTriggered: ls.fetchLyrics() }
    function fetchLyrics() {
        if (!ls.isPrimary || !media.pl || !(media.pl.trackTitle || "")) { lyrLines = []; lyrStatus = "idle"; return; }
        lyrLines = []; lyrStatus = "loading";
        var len = media.pl.lengthSupported ? Math.round(media.pl.length) : 0;
        lyrProc.running = false;
        lyrProc.command = ["sh", "-c", ls.lyrScript, "sh", media.pl.trackArtist || "", media.pl.trackTitle || "", media.pl.trackAlbum || "", len > 0 ? String(len) : ""];
        lyrProc.running = true;
    }
    readonly property string lyrScript: [
        'a="$1"; t="$2"; al="$3"; d="${4:-0}"; c="$HOME/.cache/quickintosh/lyrics"; mkdir -p "$c"',
        'k=$(printf "%s|%s" "$a" "$t" | md5sum | cut -c1-16); f="$c/$k.json"',
        '[ -s "$f" ] && { cat "$f"; exit 0; }',
        'tmp=$(mktemp); answered=0; r=""',
        'bare=$(printf "%s" "$t" | sed -E "s/ *[(\\[][^)\\]]*[)\\]]//g; s/ +- +(.*[Rr]emaster.*|[Ll]ive.*|[Rr]adio [Ee]dit.*)$//")',
        'ne() { code=$(curl -s --max-time 6 -A "Mozilla/5.0" -o "$tmp" -w "%{http_code}" -G "https://music.163.com/api/search/get" --data-urlencode "s=$1" -d type=1 -d limit=10); [ "$code" = 200 ] || return 1; answered=1',
        '  id=$(jq -r --arg t "$bare" --argjson d "$d" \'def n: ascii_downcase | gsub("[^\\\\p{L}\\\\p{N}]"; ""); ($t | n) as $q | [.result.songs[]? | select((.name | n) as $nm | ($nm == $q) or ($nm | startswith($q)) or ($q | startswith($nm))) | select($d == 0 or (((.duration / 1000) - $d) | fabs) <= 4)][0].id // empty\' "$tmp")',
        '  [ -n "$id" ] || return 1',
        '  curl -s --max-time 6 -A "Mozilla/5.0" -o "$tmp" "https://music.163.com/api/song/lyric?id=$id&lv=1" || return 1',
        '  l=$(jq -r ".lrc.lyric // empty" "$tmp"); case "$l" in *"[0"*|*"[1"*) ;; *) return 1;; esac',
        '  r=$(jq -nc --arg l "$l" "{syncedLyrics: \\$l}"); }',
        'ne "$a $bare" || ne "$bare"',
        'ua="quickintosh/1.0 (https://github.com/Quickintosh/quickintosh)"; api=https://lrclib.net/api',
        'req() { n=0; while [ $n -lt 2 ]; do code=$(curl -s --max-time 8 -A "$ua" -o "$tmp" -w "%{http_code}" -G "$@"); case "$code" in 200) answered=1; return 0;; 404) answered=1; return 1;; 429) n=$((n+1)); sleep 1.5;; *) return 1;; esac; done; return 1; }',
        'pick=\'[.[] | select(.syncedLyrics != null or .plainLyrics != null) | select($d == 0 or (((.duration // 0) - $d) | fabs) <= 4)] | ([.[] | select(.syncedLyrics != null)][0] // .[0]) // empty\'',
        'lsearch() { req "$api/search" "$@" && r=$(jq -c --argjson d "$d" "$pick" "$tmp"); }',
        '[ -z "$r" ] && lsearch --data-urlencode "track_name=$t" --data-urlencode "artist_name=$a"',
        '[ -z "$r" ] && [ "$bare" != "$t" ] && lsearch --data-urlencode "track_name=$bare" --data-urlencode "artist_name=$a"',
        '[ -z "$r" ] && lsearch --data-urlencode "q=$a $bare"',
        'rm -f "$tmp"',
        'if [ -z "$r" ] || [ "$(printf "%s" "$r" | jq -r ".syncedLyrics // empty" 2>/dev/null)" = "" ]; then',
        '  g=$(python3 "' + Quickshell.shellDir + '/assets/lockscreen/genius-lyrics.py" "$a" "$bare" "$c" 2>/dev/null || true)',
        '  if [ -n "$g" ] && [ "$g" != "{}" ]; then',
        '    gp=$(printf "%s" "$g" | jq -r ".plain // empty" 2>/dev/null)',
        '    if [ -n "$gp" ]; then r=$(jq -nc --arg p "$gp" "{plainLyrics: \\$p}"); answered=1; fi',
        '  fi',
        'fi',
        'if [ -n "$r" ]; then printf "%s" "$r" | jq -c "{synced: .syncedLyrics, plain: .plainLyrics, instrumental: .instrumental}" | tee "$f"',
        'elif [ "$answered" = 1 ]; then echo "{}" | tee "$f"',
        'else echo "{\\"retry\\":true}"; fi'
    ].join("\n")
    Process {
        id: lyrProc
        stdout: StdioCollector {
            onStreamFinished: {
                const result = Timing.lockCaptions(text)
                ls.lyrLines = result.lines
                if (result.status !== "retry") {
                    ls.lyrStatus = result.status
                } else if (ls.lyrTries >= 4) {
                    ls.lyrStatus = "offline"
                } else {
                    ++ls.lyrTries
                    ls.lyrStatus = "loading"
                    lyrRetry.restart()
                }
            }
        }
    }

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
