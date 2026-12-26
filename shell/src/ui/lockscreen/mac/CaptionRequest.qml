pragma ComponentBehavior: Bound
import QtQuick
import Quickshell
import Quickshell.Io
import "../../../island-shelf/LyricsTiming.js" as Timing

Loader {
    id: captions
    required property var player
    property var lines: []
    property string phase: "idle"
    property int retries: 0
    readonly property string title: player?.trackTitle || ""
    readonly property string artist: player?.trackArtist || ""
    readonly property string identity: JSON.stringify([artist, title])

    visible: false
    active: false
    onIdentityChanged: {
        active = false
        retry.stop()
        retries = 0
        settle.restart()
    }

    function request() {
        settle.stop()
        retry.stop()
        active = false
        lines = []
        phase = title ? "loading" : "idle"
        active = !!title
    }

    Timer {
        id: settle
        interval: 400
        onTriggered: captions.request()
    }
    Timer {
        id: retry
        interval: 12000
        onTriggered: captions.request()
    }

    sourceComponent: Item {
        id: attempt
        // Defer the read until the loader has installed this attempt.
        Component.onCompleted: Qt.callLater(() => {
            if (captions.item !== attempt || !captions.active) return
            const key = Qt.md5(captions.artist + "|" + captions.title).slice(0, 16)
            cache.path = Quickshell.env("HOME") + "/.cache/quickintosh/lyrics/" + key + ".json"
        })

        function resolve() {
            if (captions.item !== attempt || !captions.active) return
            const media = captions.player
            const seconds = media?.lengthSupported ? Math.round(media.length) : 0
            worker.command = ["python3", Quickshell.shellDir + "/assets/lockscreen/caption-source.py",
                              captions.artist, captions.title, String(seconds)]
            worker.running = true
        }

        function accept(raw) {
            if (captions.item !== attempt || !captions.active) return
            const result = Timing.lockCaptions(raw)
            captions.lines = result.lines
            if (result.status !== "retry") {
                captions.phase = result.status
            } else if (captions.retries < 4) {
                ++captions.retries
                retry.restart()
            } else {
                captions.phase = "offline"
            }
        }

        FileView {
            id: cache
            printErrors: false
            onLoadFailed: attempt.resolve()
            onLoaded: {
                const raw = text()
                let value
                try { value = JSON.parse(raw) } catch (_) {}
                if (value && typeof value === "object" && !Array.isArray(value) &&
                    (!Object.keys(value).length || value.instrumental ||
                     typeof value.synced === "string" || typeof value.plain === "string"))
                    attempt.accept(raw)
                else
                    attempt.resolve()
            }
        }
        Process {
            id: worker
            stdout: StdioCollector { onStreamFinished: attempt.accept(text) }
        }
    }
}
