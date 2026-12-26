import QtQuick
import Quickshell
import ReviewClock 1.0
import qs.services

Item {
    id: review
    required property var host
    required property Item card
    required property var query
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    readonly property var labels: ["install", "switch-0", "switch-25", "switch-50", "switch-75",
        "switch-100", "update", "doctor", "tools", "uninstall", "about", "back", "forward", "filter", "empty", "branch"]
    readonly property var indices: [0, 1, 1, 1, 1, 1, 2, 3, 4, 5, 6, 5, 6, 6, 6, 3]
    property int step: -1
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }
    function advance() {
        if (++step === labels.length) { Qt.quit(); return }
        switch (step) {
        case 0:
            ShellConfig.options.appearance.mode = theme
            card.anchors.fill = undefined
            card.width = 900
            card.height = 620
            break
        case 1: InstallerState.requestPage("DependenciesPage"); break
        case 11: host.navigateBack(); break
        case 12: host.navigateForward(); break
        case 13: query.text = host.currentItem.name.toUpperCase(); break
        case 14: query.text = "no such page"; break
        case 15:
            query.text = ""
            host.navigateBack()
            InstallerState.requestPage("DoctorPage")
            InstallerState.requestPage("unknown")
            break
        default: if (step > 5) host.navigateTo(indices[step])
        }
        driver.step(step === 1 ? 0 : step >= 2 && step <= 5 ? 25 : 600)
    }
    ReviewTime {
        id: driver
        onReady: {
            if (review.step < 0) { review.advance(); return }
            if (review.host.currentIndex !== review.indices[review.step]
                    || review.host.canGoBack !== (review.step > 0)
                    || review.host.canGoForward !== (review.step === 11)
                    || Theme.isLight !== (review.theme === "light")) { Qt.exit(4); return }
            const file = review.theme + "-" + review.labels[review.step] + ".png"
            if (!review.card.grabToImage(frame => {
                if (!frame.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + file)) { Qt.exit(2); return }
                review.advance()
            })) Qt.exit(3)
        }
    }
    Component.onCompleted: driver.step(1000)
}
