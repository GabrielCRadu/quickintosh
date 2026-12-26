import QtQuick
import QtTest
import Quickshell
import ReviewClock 1.0
import qs.ui.lockscreen.mac as Lock

ShellRoot {
    id: review
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    readonly property var times: [0, 163, 275, 325, 488, 550, 650, 825, 1100]
    readonly property bool header: Quickshell.env("REVIEW_SCENE") === "TrackHeaderReview"
    readonly property bool cached: Quickshell.env("REVIEW_SCENE") === "CachedCueReview"
    readonly property bool cues: cached || Quickshell.env("REVIEW_SCENE") === "CueReview"
    readonly property bool scenery: Quickshell.env("REVIEW_SCENE") === "MediaBackdropReview"
    readonly property bool placement: Quickshell.env("REVIEW_SCENE") === "PlacementReview"
    readonly property bool playback: Quickshell.env("REVIEW_SCENE") === "PlaybackReview"
    TestCase { id: pointer; when: false; name: "PlaybackPointer" }
    property int phase: 0
    property int sample: -2
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }
    QtObject {
        id: fixture
        property string identity: "Quickintosh QA"
        property string trackTitle: "Horizonte"
        property string trackArtist: "Quickintosh"
        property string trackArtUrl: Qt.resolvedUrl("assets/wallpapers/daniel-leone.jpg")
        property bool canGoPrevious: true
        property bool canGoNext: true
        property bool canTogglePlaying: true
        property bool canSeek: review.playback
        property bool positionSupported: review.playback
        property bool lengthSupported: review.playback
        property real length: 3900
        property real position: 72
        property int skips: 0
        function previous() { --skips }
        function next() { ++skips }
        function togglePlaying() { isPlaying = !isPlaying }
        property bool isPlaying: false
    }
    PanelWindow {
        implicitWidth: review.cues ? 840 : 480
        implicitHeight: 560
        anchors { top: true; left: true }
        Item {
            id: scene
            anchors.fill: parent
            Rectangle {
                id: background
                anchors.fill: parent
                color: review.theme === "light" ? "#abaec4" : "#141722"
            }
            Item { id: clockItem }
            Item { id: loginItem; y: 544 }
            Lock.MacNowPlaying {
                id: panel
                clock: clockItem
                login: loginItem
                sceneParent: background
                player: fixture
                onCoverNewChanged: if (review.sample === -1) {
                    review.sample = 0
                    driver.step(0)
                }
            }
        }
    }
    function control(offset) {
        const timeline = panel.timeline
        pointer.mouseClick(timeline, timeline.width / 2 + offset * panel.u, timeline.height + 23 * panel.u)
    }
    function playStep() {
        const timeline = panel.timeline
        if (sample < 0) {
            if (panel.coverNew.status !== Image.Ready) { driver.step(100); return }
            sample = 0
            if (phase === 0) {
                pointer.mouseClick(timeline, timeline.width * 0.72, timeline.height / 2)
                if (fixture.position < 2400 || fixture.position > 3400) { Qt.exit(6); return }
            } else {
                control(0)
                if (fixture.isPlaying !== (phase === 1)) { Qt.exit(7); return }
            }
            driver.step(0)
            return
        }
        const label = ["seek", "pause", "resume"][phase]
        const file = theme + "-" + label + "-" + sample * 25 + ".png"
        if (!scene.grabToImage(result => {
            if (!result.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + file)) { Qt.exit(2); return }
            if (++sample < 5) { driver.step(phase === 0 ? 120 : 90); return }
            if (++phase < 3) { sample = -1; driver.step(400); return }
            control(-61)
            if (fixture.skips !== -1) { Qt.exit(8); return }
            control(61)
            if (fixture.skips !== 0) { Qt.exit(9); return }
            fixture.canGoNext = false
            fixture.canTogglePlaying = false
            fixture.canSeek = false
            const saved = fixture.position
            control(61)
            control(0)
            pointer.mouseClick(timeline, timeline.width / 2, timeline.height / 2)
            if (fixture.skips || fixture.isPlaying || fixture.position !== saved) { Qt.exit(10); return }
            Qt.quit()
        })) Qt.exit(3)
    }
    function artwork(visible, backdrop) {
        // Older sealed packages expose the panel modes through a state object.
        if ("showArtwork" in panel) {
            panel.useBackdrop = backdrop
            panel.showArtwork = visible
        } else {
            panel.st.artBg = backdrop
            panel.st.npMode = visible ? "art" : ""
        }
    }
    function placeStep() {
        const card = panel.timeline.parent
        const times = [0, 163, 325, 488, 650]
        if (sample < 0) {
            if (panel.coverNew.status !== Image.Ready) { driver.step(100); return }
            sample = 0
            if (phase < 2) {
                const start = Math.round(card.y) + 10
                const goal = phase ? 455 : 28
                pointer.mousePress(scene, 240, start)
                pointer.mouseMove(scene, 240, start + (phase ? 35 : -35))
                pointer.mouseMove(scene, 240, goal)
                if (!card.dragging) { Qt.exit(11); return }
                pointer.mouseRelease(scene, 240, goal)
            } else {
                artwork(phase === 2, false)
            }
            driver.step(0)
            return
        }
        const mode = ["top", "bottom", "expand", "collapse"][phase]
        console.log("PLACEMENT", mode, sample, card.y, card.scale, panel.squash)
        if (sample === 4 && ((phase === 0 && card.y > 70) || (phase === 1 && card.y < 390) ||
            (phase === 2 && panel.squash !== 1) || (phase === 3 && panel.squash !== 0))) { Qt.exit(12); return }
        const file = theme + "-" + mode + "-" + sample * 25 + ".png"
        if (!scene.grabToImage(result => {
            if (!result.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + file)) { Qt.exit(2); return }
            if (++sample < 5) driver.step(times[sample] - times[sample - 1])
            else if (++phase === 4) Qt.quit()
            else { sample = -1; driver.step(500) }
        })) Qt.exit(3)
    }
    function backdropStep() {
        const times = [0, 163, 325, 488, 650]
        if (sample < 0) {
            if (panel.coverNew.status !== Image.Ready) { driver.step(100); return }
            if (phase === 2 && sample === -2) {
                panel.canvasVideo = Quickshell.env("REVIEW_PATH") + "/preview clip.mp4"
                artwork(true, true)
                sample = -3
                driver.step(1200)
                return
            }
            if (sample === -3) {
                sample = -1
                driver.step(300)
                return
            }
            artwork(phase === 0, true)
            sample = 0
            driver.step(0)
            return
        }
        const mode = ["open", "close", "video"][phase]
        const file = theme + "-" + mode + "-" + sample * 25 + ".png"
        if (!scene.grabToImage(result => {
            if (!result.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + file)) { Qt.exit(2); return }
            if (++sample < 5) driver.step(times[sample] - times[sample - 1])
            else if (++phase === 3) Qt.quit()
            else { sample = -2; driver.step(500) }
        })) Qt.exit(3)
    }
    function checkCaptionButton() {
        const timeline = panel.timeline
        const card = timeline.parent
        function click() {
            pointer.mouseClick(card, card.width - 32 * panel.u,
                               timeline.y + timeline.height + 23 * panel.u)
        }
        // The last capture has text open and the album closed.
        click()
        if (panel.showText || panel.showArtwork) { Qt.exit(16); return }
        click()
        if (!panel.lyricsMode || !panel.artMode) { Qt.exit(17); return }
        panel.player = null
        if (panel.showText || panel.showArtwork || card.presented || timeline.player !== fixture) {
            Qt.exit(18)
            return
        }
        Qt.quit()
    }
    function captionStep() {
        const times = phase === 1 ? [0, 125, 250, 375, 500] : [0, 163, 325, 488, 650]
        if (sample < 0) {
            if (panel.coverNew.status !== Image.Ready) { driver.step(100); return }
            if (phase === 0 && sample === -2) {
                if (cached) {
                    if (panel.lyrStatus !== "synced") { driver.step(100); return }
                    if (panel.lyrLines.length !== 10 || panel.lyrLines[9].text !== "J10") { Qt.exit(14); return }
                } else {
                    panel.lyrLines = ["A01", "B02", "C03", "D04", "", "F06", "G07", "H08", "I09", "J10"]
                        .map((text, index) => ({t: index * 4, text: text}))
                    panel.lyrStatus = "synced"
                }
                sample = -1
                driver.step(900)
                return
            }
            if (phase === 0) panel.showText = true
            if (phase === 1) panel.timeline.record(8)
            if (phase === 2) artwork(true, false)
            if (phase === 3) {
                panel.lyrStatus = "plain"
                artwork(false, false)
            }
            sample = 0
            driver.step(0)
            return
        }
        if (panel.lyrCur !== [0, 2, 2, -1][phase]) { Qt.exit(13); return }
        const file = theme + "-" + ["open", "advance", "side", "plain"][phase] + "-" + sample * 25 + ".png"
        if (!scene.grabToImage(result => {
            if (!result.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + file)) { Qt.exit(2); return }
            if (++sample < 5) driver.step(times[sample] - times[sample - 1])
            else if (++phase === 4) checkCaptionButton()
            else { sample = -2; driver.step(900) }
        })) Qt.exit(3)
    }
    function headerStep() {
        const card = panel.timeline.parent
        const times = phase % 2 ? [0, 163, 325, 488, 650] : [0, 105, 210, 315, 420]
        if (sample < 0) {
            if (panel.coverNew.status !== Image.Ready) { driver.step(100); return }
            // Decoding may finish on the same tick as Image.Ready. Let the
            // 400 ms cover fade finish before measuring a text-only change.
            if (phase === 0 && sample === -2) {
                sample = -1
                driver.step(500)
                return
            }
            panel.useBackdrop = false
            if (phase === 0) fixture.trackTitle = "QA 0123456789 — ABCDEFGHIJKLMNOPQRSTUVWXYZ 0123456789"
            if (phase === 2) fixture.trackArtist = ""
            if (phase === 1 || phase === 3) {
                const x = phase === 1 ? card.x + 45 * panel.u : card.x + card.width / 2
                const y = phase === 1 ? card.y + 45 * panel.u : card.y - 24 * panel.u - card.width / 2
                pointer.mouseClick(scene, x, y)
                if (panel.showArtwork !== (phase === 1)) { Qt.exit(15); return }
            }
            sample = 0
            driver.step(0)
            return
        }
        const mode = ["title", "expand", "artist", "collapse"][phase]
        const path = Quickshell.env("REVIEW_PATH") + "/" + theme + "-" + mode + "-" + sample * 25 + ".png"
        if (!scene.grabToImage(result => {
            if (!result.saveToFile(path)) { Qt.exit(2); return }
            if (++sample < 5) driver.step(times[sample] - times[sample - 1])
            else if (++phase === 4) Qt.quit()
            else { sample = -2; driver.step(900) }
        })) Qt.exit(3)
    }
    function advance() {
        if (header) { headerStep(); return }
        if (cues) { captionStep(); return }
        if (scenery) { backdropStep(); return }
        if (placement) { placeStep(); return }
        if (playback) { playStep(); return }
        if (sample === -2) {
            if (panel.coverNew.status !== Image.Ready) { driver.step(100); return }
            artwork(true, theme === "dark")
            sample = -3
            driver.step(1600)
            return
        }
        if (sample === -3) {
            sample = -1
            fixture.trackArtUrl = Qt.resolvedUrl("assets/wallpapers/jonatan.jpg")
            return
        }
        const time = times[sample]
        const t = time / 1100
        const burn = t < 0.5 ? 4*t*t*t : 1 - 4*(1-t)*(1-t)*(1-t)
        const fade = 1 - Math.pow(1 - Math.min(1, time / 650), 3)
        console.log("ALBUM", time, panel.coverProg, panel.bgProg)
        if (Math.abs(panel.coverProg - burn) > 0.00001 || Math.abs(panel.bgProg - fade) > 0.00001 ||
                panel.coverNew.status !== Image.Ready || panel.coverOld.status !== Image.Ready) {
            Qt.exit(4)
            return
        }
        const path = Quickshell.env("REVIEW_PATH") + "/" + theme + "-" + time + ".png"
        if (!scene.grabToImage(result => {
            if (!result.saveToFile(path)) { Qt.exit(2); return }
            if (++sample === times.length) Qt.quit()
            else driver.step(times[sample] - time)
        })) Qt.exit(3)
    }
    ReviewTime { id: driver; onReady: review.advance() }
    Component.onCompleted: driver.step(playback || placement || scenery || cues || header ? 1600 : 500)
}
