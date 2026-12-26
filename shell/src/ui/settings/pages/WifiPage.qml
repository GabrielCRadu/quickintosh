pragma ComponentBehavior: Bound

import qs.settingsapp
import QtQuick
import Quickshell
import QtQuick.Layouts
import QtQuick.Controls
import qs.services
import qs.components
import qs.ui.settings.widgets

ContentPage {
    id: root
    signal navigate(string page)

    readonly property bool watching: visible && !!QsWindow.window && QsWindow.window.visible

    Timer {
        interval: 4000
        running:  root.watching
        repeat:   true
        onTriggered: {
            const interacting = wifi.interacting || root._detailsOpen || root._manualJoinOpen
            if (!NetworkManager.busy && !interacting) NetworkManager.refresh()
        }
    }

    ContentSection {
        title: I18n.tr("")

        SettingsFormRow {
            Layout.fillWidth: true
            spacing: 12
            ColumnLayout {
                Layout.fillWidth: true
                CFText { text: "Wi-Fi" }
                CFText {
                    Layout.fillWidth: true
                    wrapMode: Text.WordWrap
                    gray: true
                    font.pixelSize: 12
                    text: NetworkManager.simulating ? (I18n.lang === "pt_BR" ? "Simulação" : "Simulation")
                        : !NetworkManager.wifiAvailable ? I18n.tr("No Wi-Fi adapter available")
                        : !NetworkManager.networks.length ? NetworkManager.emptyMessage
                        : I18n.tr("Configurer le Wi-Fi pour connecter cet appareil à internet.")
                }
            }
            WifiSwitch { enabled: NetworkManager.wifiAvailable }
        }

        SettingsFormRow {
            id: status
            readonly property var connection: NetworkManager.active
            visible: NetworkManager.wifiEnabled
            spacing: 10
            Layout.topMargin: 6

            Rectangle {
                implicitWidth: 30
                implicitHeight: 30
                radius: width / 2
                color: status.connection ? "white" : Theme.isLight ? "#18000000" : "#25ffffff"
                ConnectionIcon {
                    anchors.centerIn: parent
                    size: 20
                    opacity: status.connection ? 1 : 0.28
                    icon: status.connection ? wifi.signalImage(status.connection) : "wifi/nm-signal-100-symbolic.png"
                    color: status.connection ? ConnectionIconContrast.activeInk : Theme.isLight ? "#202125" : "white"
                }
                MouseArea {
                    x: -parent.x
                    y: -parent.y
                    width: Math.max(0, details.visible ? details.x - status.spacing : status.width)
                    height: status.height
                    enabled: !!status.connection
                    cursorShape: Qt.PointingHandCursor
                    onClicked: wifi.activate(status.connection)
                }
            }
            Column {
                Layout.fillWidth: true
                spacing: 1
                LabelText {
                    textFormat: Text.PlainText
                    text: status.connection?.ssid ?? I18n.tr("Non connecté")
                    color: Theme.textPrimary
                    font.pixelSize: 14
                }
                LabelText {
                    visible: !!status.connection
                    color: "#4cd964"
                    text: visible ? I18n.tr("Connecté") : ""
                }
            }
            CFVI { visible: !!status.connection?.isSecure; size: 13; gray: true; icon: "lock.svg" }
            ActionButton {
                id: details
                caption: I18n.tr("Détails…")
                visible: !!status.connection
                radius: 8
                onPressed: root.openDetails(status.connection?.ssid)
            }
        }
    }

    ContentSection {
        SettingsRow {
            objectName: "wifi-mobile-hotspot"
            Layout.fillWidth: true
            label: I18n.tr("Mobile Hotspot")
            kind: "navigate"
            value: I18n.tr(Hotspot.active ? "On" : "Off")
            onActivated: root.navigate("hotspot")
        }
    }

    component NetworkEntry: WifiNetworkRow {
        required property var modelData
        Layout.fillWidth: true
        actions: wifi
        point: modelData
        visible: !!point && !point.active
    }

    ContentSection {
        title: I18n.tr("Réseau connu")
        visible: wifi.saved.length > 0
        // Keep these delegates alive when the active network changes.
        Repeater { model: NetworkManager.networksKnown; delegate: NetworkEntry {} }
    }

    ContentSection {
        title: I18n.tr("Autres réseaux")
        visible: wifi.nearby.length > 0
        Repeater { model: wifi.nearby; delegate: NetworkEntry {} }
        SettingsFormRow {
            Layout.topMargin: 4
            Item { Layout.fillWidth: true }
            ActionButton {
                caption: I18n.tr("Autre…")
                radius: 8
                implicitWidth: 76
                onPressed: root.openManualJoin()
            }
        }
    }

    ContentSection {
        title: I18n.tr("")

        SettingsRow {
            objectName: "wifi-join-networks"
            label: I18n.tr("Ask to Join Networks")
            description: I18n.tr("Notify me when no known network is available.")
            kind: "choice"
            choices: [I18n.tr("Off"), I18n.tr("Notify")]
            selection: ShellConfig.options.wifiJoin.notify ? 1 : 0
            onPicked: index => ShellConfig.options.wifiJoin.notify = index === 1
        }
        SettingsRow {
            objectName: "wifi-join-personal"
            label: I18n.tr("Join Personal Hotspots")
            description: I18n.tr("Use a saved personal hotspot when no other known network is available.")
            kind: "choice"
            choices: [I18n.tr("Never"), I18n.tr("Ask"), I18n.tr("Automatic")]
            selection: Math.max(0, ["never", "ask", "auto"].indexOf(ShellConfig.options.wifiJoin.personal))
            onPicked: index => ShellConfig.options.wifiJoin.personal = ["never", "ask", "auto"][index]
        }
    }

    component PersonalProfile: ConfigSwitch {
        id: personalRow
        required property var profile
        readonly property string profileName: profile.name === profile.ssid ? profile.name : profile.ssid + " (" + profile.name + ")"
        text: profileName
        description: I18n.tr("Personal Hotspot")
        checked: profile.personal
        enabled: !NetworkManager.marking && !NetworkManager.simulating
        onToggled: value => NetworkManager.markPersonal(profile.uuid, value)
        Connections {
            target: NetworkManager
            function onMarkingChanged() {
                if (!NetworkManager.marking) personalRow.checked = Qt.binding(() => personalRow.profile.personal)
            }
        }
    }
    ContentSection {
        title: I18n.tr("Saved Networks")
        visible: !NetworkManager.simulating && NetworkManager.savedWifi.length > 0
        Repeater {
            model: NetworkManager.savedWifi
            delegate: PersonalProfile {
                required property var modelData
                profile: modelData
            }
        }
    }
    Connections {
        target: NetworkManager
        function onProfileErrorChanged() {
            if (NetworkManager.profileError) SettingsState.error = I18n.tr("Could not update the saved network.")
        }
    }
    Component.onCompleted: NetworkManager.refreshKnownNetworks()

    WifiActions { id: wifi; parent: root }

    // Both sheets occupy the same space and share a single overlay.
    property string sheet: ""
    readonly property bool _detailsOpen: sheet === "details"
    readonly property bool _manualJoinOpen: sheet === "join"
    property string _manualSSID: ""
    property bool _manualSecure: true
    property bool _manualError: false
    readonly property color subtle: Theme.isLight ? "#10000000" : "#18ffffff"

    function openDetails(name) {
        if (!name) return
        if (_manualJoinOpen) closeManualJoin()
        NetworkManager.fetchConnectionDetails(name)
        summary.active = true
        sheet = "details"
    }

    function closeDetails() {
        if (!_detailsOpen) return
        sheet = ""
        NetworkManager.clearConnectionDetails()
    }

    function openManualJoin() {
        if (_detailsOpen) closeDetails()
        _manualSSID = ""
        _manualSecure = true
        _manualError = false
        sheet = "join"
    }

    function closeManualJoin() {
        if (!_manualJoinOpen) return
        sheet = ""
        _manualSSID = ""
        _manualError = false
    }

    function submitManualJoin(key) {
        if (!_manualJoinOpen || NetworkManager.busy) return
        _manualError = !_manualSSID.trim()
        if (_manualError) return
        wifi.join(_manualSSID, _manualSecure ? key : "")
        closeManualJoin()
    }

    component LabelText: CFText {
        font.family: "SF Pro Text"
        font.pixelSize: 12
    }

    component ActionButton: Rectangle {
        id: button
        required property string caption
        property bool primary: false
        property bool destructive: false
        signal pressed()
        implicitHeight: 28
        implicitWidth: 70
        Layout.preferredWidth: destructive ? title.implicitWidth + 24 : implicitWidth
        radius: 7
        border.width: primary ? 0 : 1
        border.color: destructive ? "#20ffffff" : "#14ffffff"
        color: {
            if (primary) return hit.containsMouse ? Qt.lighter(Theme.accent, 1.15) : Theme.accent
            if (destructive) return hit.containsMouse ? "#14ff6b6b" : "transparent"
            return hit.containsMouse ? "#22ffffff" : root.subtle
        }
        Behavior on color { ColorAnimation { duration: ShellMotion.duration(100) } }
        LabelText {
            id: title
            anchors.centerIn: parent
            text: button.caption
            color: button.destructive ? "#ff6b6b" : Theme.textPrimary
        }
        MouseArea {
            id: hit
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            Accessible.name: button.caption
            Accessible.role: Accessible.Button
            Accessible.onPressAction: button.pressed()
            onClicked: button.pressed()
        }
    }

    component SheetFooter: RowLayout {
        id: footer
        property bool joining: false
        signal accepted()
        spacing: 8
        Layout.fillWidth: true
        Layout.topMargin: joining ? 4 : 0
        ActionButton {
            visible: !footer.joining
            caption: I18n.tr("Oublier ce réseau…")
            destructive: true
            onPressed: {
                NetworkManager.forgetNetwork(NetworkManager.detailsSSID)
                root.closeDetails()
            }
        }
        Item { Layout.fillWidth: true }
        ActionButton {
            caption: I18n.tr("Annuler")
            onPressed: root.dismiss()
        }
        ActionButton {
            caption: footer.joining ? I18n.tr("Joindre") : I18n.tr("OK")
            primary: true
            Layout.preferredWidth: footer.joining ? 70 : 60
            onPressed: footer.accepted()
        }
    }

    function dismiss() {
        if (_detailsOpen) closeDetails()
        else closeManualJoin()
    }

    // Keep details available for the next lookup. Drop the password field and its undo history on close.
    Item {
        parent: root
        anchors.fill: parent
        visible: !!root.sheet
        z: 9999
        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onClicked: root.dismiss()
            onWheel: event => event.accepted = true
        }
        Rectangle {
            anchors.centerIn: parent
            width: Math.min(parent.width - 32, root._manualJoinOpen ? 380 : 560)
            height: (root._manualJoinOpen ? form : summary).implicitHeight + 32
            radius: 14
            color: Theme.popup("#e6202020")
            border.color: "#20ffffff"
            MouseArea { anchors.fill: parent }
            SheetBody {
                id: form
                active: root._manualJoinOpen
                sourceComponent: joinForm
            }
            SheetBody {
                id: summary
                active: false
                visible: root._detailsOpen
                sourceComponent: information
            }
        }
    }

    component SheetBody: Loader {
        x: 20
        y: 20
        width: parent.width - 40
    }

    component InputGroup: Column {
        id: group
        required property string title
        property bool secret: false
        property bool invalid: false
        property alias value: field.text
        signal submitted()
        Layout.fillWidth: true
        spacing: 4
        LabelText { text: group.title; gray: true; font.pixelSize: 11 }
        TahoeField {
            id: field
            width: group.width
            height: 32
            placeholderText: group.title
            echoMode: group.secret ? TextInput.Password : TextInput.Normal
            font.pixelSize: 13
            renderType: TextRendering.at(Window.window?.devicePixelRatio ?? Screen.devicePixelRatio)
            selectionColor: "#50ffffff"
            selectedTextColor: "white"
            placeholderTextColor: "#60ffffff"
            background: Rectangle {
                radius: 8
                color: Qt.rgba(1, 1, 1, 0.12)
                border.color: group.invalid ? Qt.rgba(1, 0.42, 0.42, 0.5) : Qt.rgba(1, 1, 1, 0.18)
            }
            onAccepted: group.submitted()
        }
        LabelText {
            visible: group.invalid
            text: I18n.tr("Un nom de réseau est requis")
            font.pixelSize: 11
            color: "#ff6b6b"
        }
    }

    Component {
        id: joinForm
        ColumnLayout {
            spacing: 14
            LabelText {
                text: I18n.tr("Autre réseau")
                font.pixelSize: 15
                font.weight: Font.Bold
                color: Theme.textPrimary
            }
            LabelText {
                text: I18n.tr("Saisissez le nom d'un réseau Wi-Fi non diffusé.")
                Layout.fillWidth: true
                wrapMode: Text.WordWrap
                gray: true
            }
            InputGroup {
                title: I18n.tr("Nom du réseau")
                invalid: root._manualError
                value: root._manualSSID
                onValueChanged: {
                    root._manualSSID = value
                    if (value.trim()) root._manualError = false
                }
                onSubmitted: if (!root._manualSecure) root.submitManualJoin("")
            }
            ConfigSwitch {
                text: I18n.tr("Réseau sécurisé")
                checked: root._manualSecure
                onToggled: checked => root._manualSecure = checked
            }
            InputGroup {
                id: password
                visible: root._manualSecure
                secret: true
                title: I18n.tr("Mot de passe")
                onSubmitted: root.submitManualJoin(value)
            }
            SheetFooter { joining: true; onAccepted: root.submitManualJoin(password.value) }
        }
    }

    component Separator: Rectangle {
        Layout.fillWidth: true
        implicitHeight: 1
        color: root.subtle
    }

    component AddressGroup: ColumnLayout {
        id: group
        required property bool ipv6
        readonly property string method: ipv6 ? NetworkManager.detailsIPv6Method || "Automatiquement"
                                              : NetworkManager.detailsIPv4Method || "Utilisation du DHCP"
        readonly property var entries: ipv6
            ? [[I18n.tr("Adresse IPv6"), NetworkManager.detailsIPv6]]
            : [[I18n.tr("Adresse IP"), NetworkManager.detailsIPv4],
               [I18n.tr("Masque de sous-réseau"), NetworkManager.detailsSubnet],
               [I18n.tr("Routeur"), NetworkManager.detailsRouter]]
        Layout.fillWidth: true
        Layout.topMargin: ipv6 ? 8 : 4
        spacing: 8

        LabelText {
            text: group.ipv6 ? I18n.tr("Configuration IPv6") : I18n.tr("Configuration IPv4")
            gray: true
            font.weight: Font.Bold
            font.pixelSize: 11
        }
        RowLayout {
            Layout.fillWidth: true
            LabelText {
                Layout.preferredWidth: 150
                gray: true
                text: group.ipv6 ? I18n.tr("Configurer IPv6") : I18n.tr("Configurer IPv4")
            }
            Rectangle {
                Layout.fillWidth: true
                implicitHeight: 24
                color: "#14ffffff"
                radius: 6
                border.color: root.subtle
                RowLayout {
                    x: 8
                    width: parent.width - 14
                    height: parent.height
                    spacing: 4
                    LabelText {
                        Layout.fillWidth: true
                        text: group.method
                        color: Theme.textPrimary
                        elide: Text.ElideRight
                    }
                    CFVI { icon: "notch/chevron-down.svg"; gray: true; size: 9 }
                }
            }
        }
        Repeater {
            model: group.entries
            delegate: RowLayout {
                id: entry
                required property var modelData
                Layout.fillWidth: true
                visible: !!modelData[1]
                LabelText { Layout.preferredWidth: 150; gray: true; text: entry.modelData[0] }
                LabelText {
                    Layout.fillWidth: true
                    text: entry.modelData[1]
                    color: Theme.textPrimary
                    elide: Text.ElideRight
                }
            }
        }
    }

    Component {
        id: information
        ColumnLayout {
            id: info
            readonly property var connection: NetworkManager.active?.ssid === NetworkManager.detailsSSID
                                              ? NetworkManager.active : null
            spacing: 14
            RowLayout {
                Layout.fillWidth: true
                spacing: 8
                Rectangle {
                    implicitWidth: 28
                    implicitHeight: 28
                    radius: 14
                    color: Theme.textPrimary
                    ConnectionIcon {
                        anchors.centerIn: parent
                        size: 16
                        icon: wifi.signalImage(info.connection)
                        color: ConnectionIconContrast.activeInk
                    }
                }
                Column {
                    Layout.fillWidth: true
                    spacing: 1
                    LabelText {
                        text: NetworkManager.detailsSSID
                        textFormat: Text.PlainText
                        font.weight: Font.Bold
                        font.pixelSize: 15
                        color: Theme.textPrimary
                        elide: Text.ElideRight
                    }
                    LabelText {
                        text: info.connection ? I18n.tr("Connecté") : I18n.tr("Non connecté")
                        color: info.connection ? "#4cd964" : "#888"
                    }
                }
                Rectangle {
                    implicitWidth: 22
                    implicitHeight: 22
                    radius: 11
                    color: closeArea.containsMouse ? root.subtle : "transparent"
                    Behavior on color { ColorAnimation { duration: ShellMotion.duration(100) } }
                    CFVI { anchors.centerIn: parent; icon: "x.svg"; size: 12; gray: true }
                    MouseArea {
                        id: closeArea
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        hoverEnabled: true
                        Accessible.role: Accessible.Button
                        Accessible.name: I18n.tr("Close")
                        Accessible.onPressAction: root.closeDetails()
                        onClicked: root.closeDetails()
                    }
                }
            }
            Separator {}
            LabelText { visible: NetworkManager.detailsLoading; text: I18n.tr("Analyse en cours…"); gray: true }
            ColumnLayout {
                visible: !NetworkManager.detailsLoading
                Layout.fillWidth: true
                spacing: 8
                Repeater {
                    model: NetworkManager.savedWifi.filter(item => item.active && item.ssid === NetworkManager.detailsSSID)
                    delegate: PersonalProfile {
                        required property var modelData
                        profile: modelData
                        text: I18n.tr("Personal Hotspot")
                        description: ""
                    }
                }
                AddressGroup { ipv6: false }
                ActionButton {
                    Layout.fillWidth: true
                    Layout.topMargin: 4
                    caption: I18n.tr("Renouveler le bail DHCP")
                    onPressed: NetworkManager.renewDhcpLease(NetworkManager.detailsSSID)
                }
                AddressGroup { ipv6: true }
            }
            Separator { Layout.topMargin: 4 }
            SheetFooter { onAccepted: root.closeDetails() }
        }
    }
}
