pragma Singleton
import QtQuick
import Quickshell

Singleton {
    property bool hasPlayer: false
    property bool isPlaying: false
    property string artUrl: ""
    property string trackArtist: "QA"
    property string trackTitle: "Horizonte"
    property string trackAlbum: "02"
    property real length: 300
    property real position: 60
    property bool canSeek: true
    property bool canGoNext: true
    property bool canGoPrevious: true
    property bool canTogglePlaying: true
    property bool loopSupported: true
    property bool shuffleSupported: true
    property bool shuffle: false
    property bool loopActive: false
    property bool loopTrack: false
    property int listeners: 0
    property int skips: 0
    function watchPosition(enable) { listeners += enable ? 1 : -1 }
    function togglePlaying() { isPlaying = !isPlaying }
    function seek(seconds) { position = seconds }
    function next() { ++skips }
    function previous() { --skips }
    function toggleShuffle() { shuffle = !shuffle }
    function cycleLoop() { loopTrack = loopActive = !loopActive }
}
