pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import "MediaSessions.js" as Sessions

Singleton {
    id: root

    reloadableId: "mprisState"

    readonly property var players: Sessions.distinct(Mpris.players.values)

    property var preferredPlayer:null
    function selectPlayer(player){preferredPlayer=player}
    property var recentPlayers: []
    function playbackChanged(player) {
        if (!Sessions.distinct([player]).length) return
        if (player.isPlaying && !Sessions.keepsChoice(root.preferredPlayer, player)) root.preferredPlayer = null
        root.recentPlayers = Sessions.changed(player, root.recentPlayers, root.players)
    }
    Instantiator {
        // The model itself: a list would make every delegate anew for each player that comes or goes.
        model: Mpris.players
        delegate: QtObject {
            required property var modelData
            readonly property bool playing: modelData?.isPlaying ?? false
            onPlayingChanged: if (modelData) root.playbackChanged(modelData)
        }
    }
    readonly property MprisPlayer activePlayer: Sessions.active(root.players, root.recentPlayers, root.preferredPlayer)

    readonly property bool hasPlayer: root.activePlayer !== null
    readonly property bool isPlaying: root.activePlayer !== null && root.activePlayer.isPlaying

    readonly property string trackTitle:  root.activePlayer ? (root.activePlayer.trackTitle  || "") : ""
    readonly property string trackArtist: root.activePlayer ? (root.activePlayer.trackArtist || "") : ""
    readonly property string trackAlbum:  root.activePlayer ? (root.activePlayer.trackAlbum  || "") : ""
    readonly property string nativeArtUrl: root.activePlayer ? (root.activePlayer.trackArtUrl || "") : ""
    readonly property string artUrl: expandedArtUrl
    readonly property string compactArtUrl: root.browserPlayer ? root.applicationArtUrl : root.nativeArtUrl || root.applicationArtUrl
    readonly property var playerApplication:root.activePlayer ? AppRegistry.lookup(root.activePlayer.desktopEntry || root.activePlayer.identity || ''):null
    readonly property bool browserPlayer:!!root.activePlayer && (/webbrowser/i.test(String(root.playerApplication?.categories || '')) || /(?:ardia|chromium|chrome|firefox|brave|vivaldi|microsoft.?edge|opera|thorium|helium|librewolf|floorp|waterfox|epiphany|falkon|browser|\bzen\b)/i.test([root.activePlayer.desktopEntry,root.activePlayer.identity,root.activePlayer.dbusName].join(' ')))
    function applicationArtFor(player) {
        if (!player) return ""
        const name=player.desktopEntry || player.identity || ""
        // Missing QIcon image-provider requests can crash Qt's asynchronous
        // pixmap reader. Prefer real files and keep a local PNG as last resort.
        const candidates=[IconResolver.forApp(AppRegistry.lookup(name)),IconResolver.byName(name),IconResolver.byName(String(player.identity || "").toLowerCase())]
        return candidates.find(url=>url && !String(url).startsWith("image://")) || Quickshell.shellPath("assets/control-gallery/music.png")
    }
    function artworkFor(player) {
        if (!player) return ""
        return player===root.activePlayer ? root.expandedArtUrl : player.trackArtUrl || root.applicationArtFor(player)
    }
    readonly property string applicationArtUrl: root.applicationArtFor(root.activePlayer)
    readonly property string expandedFallbackArtUrl: (root.browserPlayer ? root.youtubeThumbnail : "") || root.applicationArtUrl
    readonly property string expandedArtUrl: root.nativeArtUrl || root.expandedFallbackArtUrl
    property string youtubeThumbnail: ""
    readonly property string youtubeKey: root.browserPlayer && !root.nativeArtUrl && root.activePlayer
        ? JSON.stringify([root.activePlayer.dbusName, root.trackTitle, String(root.activePlayer.metadata["xesam:url"] || ""), root.nativeArtUrl, String(root.activePlayer.metadata["mpris:trackid"] || "")]) : ""
    property int youtubeGeneration: 0
    property string youtubeRequest: ""
    onYoutubeKeyChanged: {
        youtubeThumbnail=""
        youtubeGeneration++
        youtubeWorker.running=false
        youtubeDelay.restart()
    }
    Timer {
        id: youtubeDelay; interval: 160
        onTriggered: {
            if (!root.youtubeKey || youtubeWorker.running) return
            const request=JSON.parse(root.youtubeKey)
            request.push(root.youtubeGeneration)
            root.youtubeRequest=JSON.stringify(request)
            youtubeWorker.running=true
        }
    }
    Process {
        id: youtubeWorker
        command: ["@@shelfPython@@/bin/python3", Quickshell.shellPath("island-shelf/youtube_thumbnail.py"), root.youtubeRequest]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const value=JSON.parse(text), request=JSON.parse(value.request)
                    const generation=request.pop()
                    if (generation===root.youtubeGeneration && JSON.stringify(request)===root.youtubeKey)
                        root.youtubeThumbnail=value.art || ""
                } catch (_) {}
            }
        }
        onExited: if (root.youtubeKey && JSON.stringify(JSON.parse(root.youtubeKey).concat([root.youtubeGeneration]))!==root.youtubeRequest) youtubeDelay.restart()
    }

    readonly property string identity:    root.activePlayer ? (root.activePlayer.identity     || "") : ""

    readonly property real position: root.activePlayer ? root.activePlayer.position : 0
    // 0 for live radio.
    function lengthOf(player) { return player ? Sessions.knownLength(player.length, player.lengthSupported) : 0 }
    readonly property real length:   root.lengthOf(root.activePlayer)

    readonly property bool canGoNext:       root.activePlayer ? root.activePlayer.canGoNext       : false
    readonly property bool canGoPrevious:   root.activePlayer ? root.activePlayer.canGoPrevious   : false
    readonly property bool canTogglePlaying: root.activePlayer ? root.activePlayer.canTogglePlaying : false
    readonly property bool canSeek:          root.activePlayer ? (root.activePlayer.canSeek && root.activePlayer.positionSupported && root.length > 0) : false

    readonly property bool shuffleSupported: root.activePlayer ? (root.activePlayer.shuffleSupported && root.activePlayer.canControl) : false
    readonly property bool shuffle:          root.activePlayer ? root.activePlayer.shuffle : false
    readonly property bool loopSupported:    root.activePlayer ? (root.activePlayer.loopSupported && root.activePlayer.canControl) : false
    readonly property bool loopActive:       root.activePlayer ? root.activePlayer.loopState !== MprisLoopState.None : false
    readonly property bool loopTrack:        root.activePlayer ? root.activePlayer.loopState === MprisLoopState.Track : false

    property int positionWatchers: 0
    property int fastWatchers: 0

    Timer {
        interval: root.fastWatchers > 0 ? 250 : 1000
        repeat: true
        running: root.positionWatchers > 0 && root.isPlaying && root.activePlayer !== null && root.activePlayer.positionSupported
        onTriggered: root.activePlayer.positionChanged()
    }

    function watchPosition(on) { root.positionWatchers = Math.max(0, root.positionWatchers + (on ? 1 : -1)) }

    function togglePlaying() { if (root.activePlayer) root.activePlayer.togglePlaying() }
    function next()          { if (root.activePlayer) root.activePlayer.next() }
    function previous()      { if (root.activePlayer) root.activePlayer.previous() }
    function seek(pos)       { if (root.activePlayer && root.canSeek) root.activePlayer.position = pos }
    function toggleShuffle() { if (root.shuffleSupported) root.activePlayer.shuffle = !root.activePlayer.shuffle }

    function cycleLoop() {
        if (!root.loopSupported) return
        var next = root.activePlayer.loopState === MprisLoopState.None ? MprisLoopState.Playlist
                 : root.activePlayer.loopState === MprisLoopState.Playlist ? MprisLoopState.Track
                 : MprisLoopState.None
        root.activePlayer.loopState = next
    }
}
