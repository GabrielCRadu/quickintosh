import QtQuick
import Quickshell
import Quickshell.Services.UPower
import ReviewClock 1.0
import qs.services
import qs.ui.osd

ShellRoot {
    id: review
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    readonly property var series: ["volume", "louder", "mute", "display", "keyboard", "hide",
                                   "low", "critical", "charge", "full", "dismiss", "bt", "empty", "earbuds", "close"]
    property int phase: -1
    property int frame: 0
    property int increment: 0
    OSD { id: level; batteryShowing: battery.isShowing }
    BatteryOSD { id: battery }
    BTBatteryPopup { id: headset; xPos: 152; deviceName: "Headphones"; pct: 15 }
    function begin() {
        ++phase
        frame = 0
        increment = 0
        switch (series[phase]) {
        case "volume":
            if (level._visible || battery.isShowing || !battery._ready) return Qt.exit(4)
            level.sink.audio.volume = 0.3
            increment = 30
            break
        case "louder": level.sink.audio.volume = 0.9; increment = 50; break
        case "mute": level.sink.audio.muted = true; increment = 75; break
        case "display": level.brtValue = 0.75; increment = 75; break
        case "keyboard":
            level._kbdReady = true
            level.kbdBrtValue = 0.25
            increment = 75
            break
        case "hide": level.blocked = true; increment = 30; break
        case "low":
            level.blocked = false
            battery.testBattery.percentage = 0.2
            increment = 55
            break
        case "critical":
            battery.testBattery.percentage = 0.05
            level.sink.audio.volume = 0.4
            break
        case "charge": battery.testBattery.state = UPowerDeviceState.Charging; break
        case "full": battery.testBattery.percentage = 1; break
        case "dismiss": battery.dismiss(); increment = 55; break
        case "bt": headset.toggle(); increment = 55; break
        case "empty": headset.pct = -1; break
        case "earbuds": headset.pct = 68; headset._isAirpods = true; break
        case "close": headset.dismiss(); increment = 55; break
        default: Qt.quit(); return
        }
        driver.step(increment ? 0 : 250)
    }
    ReviewTime {
        id: driver
        onReady: {
            if (review.phase < 0) { review.begin(); return }
            const i = review.phase
            const panel = i < 6 ? level.reviewWindow : i < 11 ? battery.reviewWindow : headset.reviewWindow
            if (!panel || Theme.mode !== review.theme || level._visible !== (i < 5)
                || battery.isShowing !== (i >= 6 && i < 10) || headset._visible !== (i >= 11 && i < 14)) {
                console.error("Wrong indicator", i, level._visible, battery.isShowing, Theme.mode)
                Qt.exit(5)
                return
            }
            const key = review.series[i] + (review.increment ? "-" + review.frame * 25 : "")
            const path = Quickshell.env("REVIEW_PATH") + "/" + review.theme + "-" + key + ".png"
            if (!panel.reviewFrame.grabToImage(result => {
                if (!result.saveToFile(path)) { Qt.exit(2); return }
                if (review.increment && ++review.frame < 5) driver.step(review.increment)
                else review.begin()
            })) Qt.exit(3)
        }
    }
    Component.onCompleted: {
        ShellConfig.options.appearance.mode = theme
        ShellConfig.options.topbar.notchVisible = false
        driver.step(6000)
    }
}
