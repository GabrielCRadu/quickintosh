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
    property int frame: -1
    property int step: -1
    readonly property var actions: ["run", "write", "edit", "read"]
    function advanceQueue() {
        const tools = panel.reviewTools
        if (++step === 0) {
            tools.enqueueFromToolCall("run", {command: "printf Quickintosh"})
            tools.enqueueFromToolCall("write", {path: "/tmp/note.txt", content: "First line\nSecond line"})
            tools.enqueueFromToolCall("edit", {path: "/tmp/note.txt", old_text: "First", new_text: "Edited"})
            tools.enqueueFromToolCall("read", {path: "/tmp/note.txt"})
        } else tools.dequeue()
        if (step === actions.length) return Qt.exit(tools.current === null ? 0 : 7)
        if (tools.current?.type !== actions[step] || tools.queue.length !== actions.length - step) return Qt.exit(8)
        frame = 0
        clock.step(0)
    }

    AiWindow { id: panel }
    ReviewTime {
        id: clock
        onReady: {
            if (review.frame < 0) {
                if (!AiChats.loaded || !AiConfig.keysLoaded || !I18n.ready) { clock.step(50); return }
                if (AiChats.chats.length !== 1 || ShellMotion.fade() !== 300) { Qt.exit(6); return }
                AiChats.loadChat(AiChats.chats[0].id, chat => {
                    if (!chat || chat.messages.length !== 2) { Qt.exit(5); return }
                    panel.session.entries = chat.messages
                    panel.session.messages = chat.messages
                    panel.opened = true
                    review.frame = 0
                    clock.step(700)
                })
                return
            }
            if (!panel.preview || Theme.mode !== review.theme) { Qt.exit(4); return }
            if (review.step < 0) return review.advanceQueue()
            const path = Quickshell.env("REVIEW_PATH") + "/" + review.theme + "-" + review.actions[review.step] + "-" + review.frame * 25 + ".png"
            if (!panel.preview.grabToImage(result => {
                if (!result.saveToFile(path)) { Qt.exit(2); return }
                if (++review.frame > 4) review.advanceQueue()
                else clock.step(125)
            })) Qt.exit(3)
        }
    }
    Component.onCompleted: {
        clock.freezeCaret()
        ShellConfig.options.appearance.mode = theme
        clock.step(500)
    }
}
