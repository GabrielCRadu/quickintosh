pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io

// A request owns its process and collector. Discard both on a track change
// so a late result cannot replace the next track's background.
Loader {
    id: lookup
    required property var player
    property string path: ""
    readonly property string query: identify(player)
    active: false
    visible: false

    function identify(entry) {
        if (!entry) return ""
        const info = entry.metadata ?? {}
        const pattern = /(?:spotify:track:|open\.spotify\.com\/track\/|\/com\/spotify\/track\/)([a-z0-9]{22})(?![a-z0-9])/i
        for (const value of [info["xesam:url"], info["mpris:trackid"], entry.uniqueId]) {
            const match = pattern.exec(value ?? "")
            if (match) return match[1]
        }
        // An untagged Spotify player can still be resolved through playerctl.
        if (!/spotify/i.test(entry.identity ?? "")) return ""
        return [entry.trackArtist, entry.trackTitle].join(" ").trim()
    }

    onQueryChanged: {
        active = false
        settle.restart()
    }
    Timer {
        id: settle
        interval: 500
        onTriggered: {
            lookup.path = ""
            lookup.active = lookup.query !== ""
        }
    }
    sourceComponent: Item {
        id: request
        Process {
            command: ["python3", Quickshell.shellDir + "/assets/lockscreen/spotify-canvas.py", lookup.query]
            running: true
            stdout: StdioCollector {
                onStreamFinished: {
                    if (lookup.item === request && lookup.active)
                        lookup.path = text.trim()
                }
            }
        }
    }
}
