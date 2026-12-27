pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Window
import qs.components
import qs.services

WidgetBase {
    id: widget
    fullBleed: true
    readonly property bool compact: size === "s"
    readonly property bool tall: size === "l"
    readonly property bool horizontal: size === "m"
    readonly property real unit: Math.max(0.01, Math.min(width / (compact ? 202 : 446),
                                                        height / (tall ? 446 : 202)))
    readonly property real columns: width / unit
    readonly property real rows: height / unit
    readonly property real margin: 23
    readonly property real coverSide: compact ? Math.max(1, Math.min(columns - 2 * margin, rows - 110))
                                             : rows - (tall ? 218 : 142)
    readonly property real start: horizontal ? margin + coverSide + 18 : margin
    readonly property real labelWidth: columns - start - margin - (horizontal ? 50 : 0)
    readonly property string family: widgetData?.widgetFont || "SF Pro Text"
    readonly property bool dark: !look?.light
    readonly property bool connected: MprisState.hasPlayer
    readonly property bool playing: MprisState.isPlaying
    readonly property bool presented: visible && !isSnapshot && !!Window.window?.visible
                                     && Window.window.contentItem.opacity > 0
    property bool lyricsOn: false
    readonly property bool reading: lyricsOn && !compact && visible
    property bool listening: false
    property bool following: false

    function subscribe(position, captions) {
        if (listening !== position) {
            listening = position
            MprisState.watchPosition(position)
        }
        if (following !== captions) {
            following = captions
            LyricsState.watch(captions)
        }
    }
    onPresentedChanged: subscribe(presented, presented && reading)
    onReadingChanged: subscribe(presented, presented && reading)
    Component.onCompleted: subscribe(presented, presented && reading)
    Component.onDestruction: subscribe(false, false)

    function ink(night, day) {
        return dark ? Qt.rgba(1, 1, 1, night) : Qt.rgba(0, 0, 0, day)
    }
    readonly property color primary: ink(0.90, 0.86)
    readonly property color secondary: ink(0.52, 0.50)
    readonly property color action: ink(0.78, 0.72)
    readonly property color subdued: ink(0.52, 0.48)
    readonly property url artwork: {
        const value = String(MprisState.artUrl || "")
        if (!value.startsWith("/")) return value
        return "file://" + encodeURI(value).replace(/#/g, "%23").replace(/\?/g, "%3F")
    }

    AlbumPalette {
        anchors.fill: parent
        visible: !!widget.look && !widget.look.glass
        border.color: widget.look?.rim || "transparent"
        artwork: widget.artwork
        playingSource: widget.connected
        dark: widget.dark
    }

    component Fade: NumberAnimation { duration: ShellMotion.duration(240) }
    PlayerArt {
        x: (widget.tall ? (widget.columns - widget.coverSide) / 2 : widget.margin) * widget.unit
        y: widget.margin * widget.unit
        width: widget.coverSide * widget.unit
        height: width
        r: widget.unit * 11
        source: widget.artwork
        opacity: widget.reading ? 0 : 1
        Behavior on opacity { Fade {} }
    }

    component Caption: Text {
        font.family: widget.family
        renderType: Text.CurveRendering
        color: widget.secondary
        verticalAlignment: Text.AlignVCenter
    }

    Item {
        id: transcript
        x: widget.start * widget.unit
        y: widget.margin * widget.unit
        width: widget.labelWidth * widget.unit
        height: widget.coverSide * widget.unit
        ListView {
            id: cues
            anchors.fill: parent
            clip: true
            opacity: widget.reading && LyricsState.status === "ok" ? 1 : 0
            visible: opacity > 0
            Behavior on opacity { Fade {} }
            model: LyricsState.lines
            spacing: widget.unit * 8
            boundsBehavior: Flickable.StopAtBounds
            interactive: !LyricsState.synced
            readonly property int selected: LyricsState.indexAt(MprisState.position)
            currentIndex: interactive ? 0 : Math.max(0, selected)
            highlightRangeMode: interactive ? ListView.NoHighlightRange : ListView.StrictlyEnforceRange
            highlightMoveDuration: 380
            preferredHighlightBegin: height / 2 - widget.unit * 22
            preferredHighlightEnd: height / 2 + widget.unit * 22
            delegate: Caption {
                id: row
                required property var modelData
                required property int index
                width: cues.width - widget.unit * 6
                text: modelData.text || I18n.tr("\u266a")
                wrapMode: Text.WordWrap
                font.pixelSize: widget.unit * (widget.tall ? 22 : 17)
                font.weight: Font.Bold
                color: widget.primary
                opacity: cues.interactive ? 0.9 : index === cues.selected ? 1 : 0.35
                Behavior on opacity { NumberAnimation { duration: ShellMotion.duration(260) } }
                MouseArea {
                    anchors.fill: parent
                    enabled: LyricsState.synced && MprisState.canSeek
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: MprisState.seek(row.modelData.t)
                }
            }
        }
        Caption {
            anchors.fill: parent
            visible: widget.reading && LyricsState.status !== "ok"
            horizontalAlignment: Text.AlignHCenter
            text: LyricsState.status === "loading" ? I18n.tr("Loading lyrics…") : I18n.tr("No lyrics found")
            font.pixelSize: widget.unit * (widget.tall ? 17 : 14)
            font.weight: Font.DemiBold
        }
    }

    component Control: PlayerBtn {
        hasPlayer: widget.connected
        dark: widget.dark
        fam: "SF Pro Text"
        col: widget.action
        visible: !widget.compact
        width: 56 * widget.unit
        height: 44 * widget.unit
        y: (widget.rows - 44) * widget.unit - height / 2
    }
    Control {
        kind: "lyrics"
        x: (widget.columns - widget.margin - 38) * widget.unit
        y: (widget.tall ? 14 : 18) * widget.unit
        width: 38 * widget.unit
        height: width
        gw: widget.unit * 24
        gh: widget.unit * 20
        on: widget.lyricsOn
        col: on ? widget.action : widget.subdued
        enabledBtn: widget.connected
        onClicked: widget.lyricsOn = !widget.lyricsOn
    }

    readonly property real titleCenter: horizontal ? margin + coverSide / 2 - 16 : rows - (compact ? 60 : 165)
    readonly property real detailCenter: horizontal ? margin + coverSide / 2 + 16 : rows - (compact ? 31 : 137.5)
    readonly property bool hideLabels: horizontal && reading
    Caption {
        x: widget.start * widget.unit
        y: widget.titleCenter * widget.unit - height / 2
        width: widget.labelWidth * widget.unit
        height: 30 * widget.unit
        opacity: widget.hideLabels ? 0 : 1
        Behavior on opacity { Fade {} }
        color: widget.primary
        font.pixelSize: widget.unit * (widget.compact ? 21 : 24)
        font.weight: Font.DemiBold
        elide: Text.ElideRight
        text: widget.connected ? MprisState.trackTitle || I18n.tr("Unknown Title") : I18n.tr("Not Playing")
    }
    MarqueeText {
        x: (widget.start - 17) * widget.unit
        y: widget.detailCenter * widget.unit - height / 2
        width: (widget.labelWidth + 34) * widget.unit
        opacity: widget.hideLabels ? 0 : 1
        Behavior on opacity { Fade {} }
        text: widget.connected ? [MprisState.trackArtist, MprisState.trackAlbum].filter(Boolean).join(" — ")
                               : I18n.tr("Open a music app")
        color: widget.secondary
        fam: "SF Pro Text"
        weight: Font.Medium
        pixelSize: widget.unit * (widget.compact ? 18 : 21)
        startPad: widget.unit * 17
        still: widget.desktopWidget && RenderingState.desktopHidden
        fade: widget.unit * 20
    }

    MediaProgress {
        anchors.fill: parent
        visible: !widget.compact
        unit: widget.unit
        inset: widget.margin
        family: widget.family
        foreground: widget.secondary
        rail: widget.ink(0.14, 0.10)
        fill: widget.ink(0.58, 0.50)
        highlight: widget.ink(0.78, 0.66)
    }

    component Mode: Control {
        width: 44 * widget.unit
        col: on ? widget.action : widget.subdued
        gw: 26 * widget.unit
    }
    Mode {
        kind: "shuffle"
        x: 25 * widget.unit
        gh: widget.unit * 21
        on: MprisState.shuffle
        enabledBtn: MprisState.shuffleSupported
        onClicked: MprisState.toggleShuffle()
    }
    component Skip: Control {
        required property bool forward
        x: (forward ? 0.70 : 0.30) * widget.width - width / 2
        kind: forward ? "next" : "prev"
        gw: 44 * widget.unit
        gh: 25 * widget.unit
        enabledBtn: forward ? MprisState.canGoNext : MprisState.canGoPrevious
        onClicked: forward ? MprisState.next() : MprisState.previous()
    }
    Skip { forward: false }
    Control {
        visible: true
        x: widget.compact ? (widget.columns - widget.margin - 46) * widget.unit : (widget.width - width) / 2
        y: widget.compact ? 23 * widget.unit : (widget.rows - 44) * widget.unit - height / 2
        width: (widget.compact ? 46 : 56) * widget.unit
        height: (widget.compact ? 46 : 52) * widget.unit
        kind: widget.playing ? "pause" : "play"
        col: widget.compact ? widget.action : widget.ink(0.84, 0.78)
        gw: (widget.compact ? 22 : widget.playing ? 30 : 32) * widget.unit
        gh: (widget.compact ? 26 : 38) * widget.unit
        enabledBtn: MprisState.canTogglePlaying
        onClicked: MprisState.togglePlaying()
    }
    Skip { forward: true }
    Mode {
        kind: "repeat"
        x: (widget.columns - 69) * widget.unit
        gh: widget.unit * 22
        on: MprisState.loopActive
        badge: MprisState.loopTrack ? "1" : ""
        enabledBtn: MprisState.loopSupported
        onClicked: MprisState.cycleLoop()
    }
}
