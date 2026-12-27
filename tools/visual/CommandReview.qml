import QtQuick
import Quickshell
import ReviewClock 1.0
import qs.services
import qs.ui.topbar.statusarea.ai

ShellRoot {
    id: review
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }
    property int frame: 0
    property int step: -1
    readonly property var groups: ["help", "models", "providers", "chat", "keys", "formats"]
    readonly property var inputs: ["/", "/model set ", "/provider set ", "/chat ", "/key ", "/add local https://example.invalid "]

    PanelWindow {
        implicitWidth: 480
        implicitHeight: 560
        anchors { top: true; left: true }
        Rectangle {
            id: scene
            color: Theme.isLight ? "#f2f2f2" : "#242424"
            anchors.fill: parent
            SlashMenu {
                id: choices
                x: 18
                y: 16
                width: parent.width - 36
                height: 360
                active: true
            }
        }
    }
    function next() {
        if (++step === groups.length) return Qt.quit()
        choices.selectedIndex = 0
        choices.items = AiCommands.suggest(inputs[step])
        if (choices.items.length < 2) return Qt.exit(5)
        frame = -1
        clock.step(250)
    }
    ReviewTime {
        id: clock
        onReady: {
            if (review.step < 0) {
                if (!AiConfig.keysLoaded || !I18n.ready) { clock.step(50); return }
                AiConfig.provider = "anthropic"
                return review.next()
            }
            if (review.frame < 0) {
                choices.selectedIndex = 1
                review.frame = 0
                return clock.step(0)
            }
            const path = Quickshell.env("REVIEW_PATH") + "/" + review.theme + "-" + review.groups[review.step] + "-" + review.frame * 25 + ".png"
            if (!scene.grabToImage(result => {
                if (!result.saveToFile(path)) { Qt.exit(2); return }
                if (++review.frame > 4) review.next()
                else clock.step(20)
            })) Qt.exit(3)
        }
    }
    Component.onCompleted: {
        ShellConfig.options.appearance.mode = theme
        clock.step(500)
    }
}
