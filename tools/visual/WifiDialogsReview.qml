import QtQuick
import Quickshell
import ReviewClock 1.0
import qs.services
import qs.ui.settings.pages as SettingsViews

ShellRoot {
    id: review
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    readonly property var states: ["manual", "invalid", "open", "secure", "empty", "addresses", "offline"]
    readonly property var times: [0, 63, 125, 188, 250]
    property int stage: -1
    property int frame: 0
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }

    PanelWindow {
        implicitWidth: 600
        implicitHeight: 720
        anchors { top: true; left: true }
        Rectangle {
            id: scene
            anchors.fill: parent
            color: review.theme === "light" ? "#fafafa" : "#1c1c1e"
            SettingsViews.WifiPage { id: page; anchors.fill: parent }
        }
    }

    function next() {
        frame = 0
        if (++stage === states.length) {
            page.closeDetails()
            if (NetworkManager.detailsSSID || page._detailsOpen) Qt.exit(9)
            else Qt.quit()
            return
        }
        switch (states[stage]) {
        case "manual": page.openManualJoin(); break
        case "invalid": page.submitManualJoin(""); break
        case "open":
            page._manualSSID = "Studio 5G"
            page._manualSecure = false
            break
        case "secure": page._manualSecure = true; break
        case "empty":
            page.closeManualJoin()
            NetworkManager.detailsSSID = "Casa_5G"
            page.openDetails("Casa_5G")
            break
        case "addresses":
            NetworkManager.addresses = {method4:"DHCP", ipv4:"192.0.2.15", subnet:"255.255.255.0",
                                        router:"192.0.2.1", method6:"Automatic", ipv6:"2001:db8::15"}
            NetworkManager.savedWifi = [{active:true, name:"Casa_5G", ssid:"Casa_5G", personal:false, uuid:"sample"}]
            break
        case "offline": NetworkManager.preview = "idle"; break
        }
        driver.step(0)
    }

    function capture() {
        if (stage < 0) {
            NetworkManager.preview = "Casa_5G"
            next()
            return
        }
        if (Theme.mode !== theme || page._manualJoinOpen !== (stage < 4)
                || page._detailsOpen !== (stage >= 4) || (stage === 1 && !page._manualError)
                || (stage === 2 && page._manualError) || !NetworkManager.simulating) { console.error("Stage", stage, Theme.mode, NetworkManager.preview, page._manualJoinOpen, page._manualError); return Qt.exit(5) }
        const path = Quickshell.env("REVIEW_PATH") + "/" + theme + "-" + states[stage] + "-" + frame * 25 + ".png"
        if (!scene.grabToImage(result => {
            if (!result.saveToFile(path)) return Qt.exit(2)
            if (++frame === times.length) next()
            else driver.step(times[frame] - times[frame - 1])
        })) Qt.exit(3)
    }
    ReviewTime { id: driver; onReady: review.capture() }
    Component.onCompleted: {
        ShellConfig.options.appearance.mode = theme
        NetworkManager.preview = "Casa_5G"
        driver.step(1200)
    }
}
