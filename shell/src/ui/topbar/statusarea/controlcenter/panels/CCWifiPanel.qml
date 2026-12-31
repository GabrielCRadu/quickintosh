pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.services
import qs.components

Item {
    id: root

    signal closeRequested()
    onVisibleChanged: if (!visible) closeContextMenu()
    readonly property bool connectivityPanel: true
    readonly property color separatorInk: Theme.ink(root, false)
    readonly property color divider: Qt.rgba(separatorInk.r, separatorInk.g, separatorInk.b, 0.14)

    readonly property int maxScrollHeight: 360
    readonly property bool needsKeyboard: wifi.interacting
    property bool settled: false
    Timer { interval: 700; running: true; onTriggered: root.settled = true }
    function closeContextMenu() { wifi.selected = null }

    property bool opened: false
    onOpenedChanged: if (opened && !NetworkManager.busy) NetworkManager.refresh()

    Timer {
        interval: root.opened ? 1000 : 30000
        running:  NetworkManager.wifiEnabled && NetworkManager.wifiAvailable
        repeat:   true
        onTriggered: {
            if (!NetworkManager.busy) {
                NetworkManager.refresh()
            }
        }
    }

    property bool expanded: false
    readonly property bool hasNearby: wifi.nearby.length > 0
    implicitHeight: body.implicitHeight

    ColumnLayout {
        id: body
        width: root.width
        spacing: 0

        Item {
            Layout.topMargin: 10
            Layout.fillWidth: true
            height: 54
            CFText {
                x: 20
                anchors.verticalCenter: parent.verticalCenter
                font.pixelSize: 17
                font.weight: Font.DemiBold
                text: I18n.tr("Wi-Fi")
            }
            WifiSwitch {
                anchors.verticalCenter: parent.verticalCenter
                x: body.width - width - 20
            }
        }
        Rule { Layout.leftMargin: 20 }
        ScrollView {
            id: viewport
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(root.maxScrollHeight, list.implicitHeight)
            clip: true
            ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
            ScrollBar.vertical: ScrollBar {
                id: thumb
                parent: viewport
                width: 4
                x: viewport.width - width
                background: Item {}
                contentItem: Rectangle {
                    radius: 2
                    implicitWidth: thumb.width
                    color: "#50ffffff"
                    opacity: thumb.pressed ? .9 : thumb.hovered ? .7 : 0
                    Behavior on opacity { NumberAnimation { duration: ShellMotion.effects(.75) } }
                }
            }

            Column {
                id: list
                width: viewport.width
                topPadding: 10
                bottomPadding: 8
                Notice {
                    width: list.width
                    height: 30
                    visible: !NetworkManager.networks.length
                    text: NetworkManager.emptyMessage
                }
                AbstractButton {
                    width: list.width
                    height: 30
                    visible: NetworkManager.simulating
                    onClicked: NetworkManager.selectPreview("")
                    contentItem: Notice {
                        text: I18n.lang === "pt_BR" ? "Encerrar simulação" : "End simulation"
                    }
                }

                ListTitle { text: I18n.tr("Connecté"); available: !!NetworkManager.active }
                PanelNetwork { point: NetworkManager.active; current: true }
                Item { width: list.width; height: NetworkManager.networksKnown.length ? 8 : 0 }
                ListTitle { text: I18n.tr("Réseaux connus"); available: wifi.saved.length > 0 }
                Repeater { model: ScriptModel { values: wifi.saved } delegate: ListedNetwork {} }
                Item { width: list.width; height: 8 }

                Rule {
                    opacity: root.hasNearby ? 1 : 0
                    Behavior on opacity { Fade {} }
                }
                CFText {
                    text: I18n.tr("Autres réseaux")
                    width: list.width
                    height: root.hasNearby ? 38 : 0
                    clip: true
                    gray: true
                    font.pixelSize: 13
                    leftPadding: 20
                    verticalAlignment: Text.AlignVCenter
                    opacity: root.hasNearby ? 1 : 0
                    Behavior on opacity { Fade {} }
                    CFVI {
                        x: list.width - width - 20
                        anchors.verticalCenter: parent.verticalCenter
                        size: 14
                        icon: "chevron-right.svg"
                        rotation: root.expanded ? 90 : 0
                        Behavior on rotation { NumberAnimation { duration: ShellMotion.effects() } }
                    }
                    MouseArea {
                        anchors.fill: parent
                        function padActivate() { root.expanded = !root.expanded }
                        onClicked: padActivate()
                    }
                }
                Column {
                    width: list.width
                    clip: true
                    height: root.expanded ? implicitHeight : 0
                    opacity: root.expanded ? 1 : 0
                    Behavior on opacity { Fade {} }
                    Repeater { model: ScriptModel { values: wifi.nearby } delegate: ListedNetwork {} }
                }
            }
        }
        Rule { Layout.leftMargin: 20 }
        Item {
            Layout.fillWidth: true
            height: 44
            CFText {
                x: 20
                anchors.verticalCenter: parent.verticalCenter
                gray: true
                font.pixelSize: 14
                text: I18n.tr("Paramètres Wi-Fi…")
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                function padActivate() {
                    SettingsLauncher.open("WifiPage")
                    root.closeRequested()
                }
                onClicked: padActivate()
            }
        }
    }

    component Fade: NumberAnimation {
        duration: ShellMotion.fade()
        easing.type: Easing.BezierSpline
        easing.bezierCurve: ShellMotion.effectsCurve
    }
    component Rule: Rectangle {
        x: 20
        width: body.width - 40
        height: 1
        color: root.divider
    }
    component Notice: CFText {
        font.pixelSize: 13
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
    }

    WifiActions { id: wifi }

    component ListedNetwork: PanelNetwork {
        required property var modelData
        point: modelData
    }

    component PanelNetwork: WifiNetworkRow {
        width: parent.width
        panel: true
        actions: wifi
        animateEntry: root.settled
    }

    component ListTitle: CFText {
        required property bool available
        gray: true
        visible: available
        font.pixelSize: 13
        clip: true
        leftPadding: 20
        bottomPadding: 4
        opacity: available ? 1 : 0
        Behavior on opacity { Fade {} }
    }
}
