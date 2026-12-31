pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import QtQuick.Controls
import QtQuick.Effects
import qs.services

Item {
    id: row
    required property WifiActions actions
    required property var point
    property bool panel: false
    property bool current: false
    property bool animateEntry: false
    readonly property int inset: panel ? 20 : 0
    readonly property string family: panel ? "SF Pro Display" : "SF Pro Text"
    readonly property string name: point?.ssid ?? ""
    readonly property bool editing: !current && !!point?.isSecure && actions.prompt === name
    readonly property bool retry: editing && actions.rejected.has(name)
    readonly property string failure: current || editing || !name ? "" : NetworkManager.failureMessage(name)
    readonly property bool pending: !!name && name === (current ? actions.leaving : actions.joining)
    property bool ready: !animateEntry
    Component.onCompleted: ready = true

    implicitHeight: !point || !ready ? 0 : summary.height + (editing ? editor.height + (panel ? 4 : 0)
        : failure ? warning.implicitHeight + (panel ? 8 : 10) : 0)
    visible: !panel || implicitHeight > 0
    clip: panel
    opacity: visible ? 1 : 0
    Behavior on opacity {
        enabled: row.panel
        NumberAnimation { duration: ShellMotion.fade(); easing.type: Easing.BezierSpline; easing.bezierCurve: ShellMotion.effectsCurve }
    }

    Rectangle {
        anchors.fill: parent
        anchors.margins: 4
        radius: 10
        color: hit.containsMouse && !row.editing ? "#15ffffff" : "transparent"
    }
    RowLayout {
        id: summary
        x: row.inset
        width: row.width - 2 * x
        height: 44
        spacing: 14
        Rectangle {
            implicitWidth: 30
            implicitHeight: 30
            radius: 15
            color: row.current ? "white" : Theme.isLight ? "#18000000" : "#25ffffff"
            ConnectionIcon {
                anchors.centerIn: parent
                size: 20
                icon: row.actions.signalImage(row.point)
                color: row.current ? ConnectionIconContrast.activeInk : Theme.isLight ? "#202125" : "white"
            }
        }
        CFText {
            Layout.fillWidth: true
            font.family: row.family
            font.pixelSize: 14
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: row.name
        }
        CFText {
            visible: row.pending
            gray: true
            font.family: row.family
            font.pixelSize: 12
            text: row.current ? I18n.tr("Déconnexion…") : I18n.tr("Connexion…")
        }
        Image {
            id: lock
            readonly property color ink: Theme.ink(lock, true)
            readonly property int pixels: Math.ceil(48 * Math.max(1, Screen.devicePixelRatio))
            visible: !!row.point?.isSecure
            Layout.preferredWidth: 16
            Layout.preferredHeight: 16
            source: Qt.resolvedUrl("../assets/icons/lock.svg")
            sourceSize: Qt.size(pixels, pixels)
            fillMode: Image.PreserveAspectFit
            layer.enabled: true
            layer.smooth: true
            layer.textureSize: Qt.size(pixels, pixels)
            layer.effect: MultiEffect { colorization: 1; colorizationColor: lock.ink }
        }
    }
    MouseArea {
        id: hit
        width: row.width
        height: summary.height
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        Accessible.role: Accessible.Button
        Accessible.name: row.name
        Accessible.onPressAction: padActivate()
        function padActivate() { row.actions.activate(row.point) }
        function padContext() { menuAt(width / 2, height / 2) }
        function menuAt(px, py) {
            if (row.point) row.actions.showFor(row.point, mapToItem(row.actions.parent, px, py))
        }
        onClicked: event => {
            if (event.button === Qt.RightButton) menuAt(event.x, event.y)
            else padActivate()
        }
    }
    CFText {
        id: warning
        x: row.inset + 44
        y: summary.height
        width: row.width - x - (row.panel ? 20 : 12)
        visible: !!row.failure
        text: row.failure
        textFormat: Text.PlainText
        font.family: row.family
        font.pixelSize: 11
        color: "#ff6b6b"
        wrapMode: Text.WordWrap
    }

    // Keep password data only while the editor is open.
    Loader {
        id: editor
        x: row.inset
        y: summary.height
        width: summary.width
        active: row.editing
        sourceComponent: Item {
            implicitHeight: row.panel ? (row.retry ? 64 : 44)
                : key.height + 8 + (row.retry ? hint.implicitHeight + hint.bottomPadding : 0)
            opacity: 0
            Component.onCompleted: {
                opacity = 1
                key.forceActiveFocus()
            }
            Behavior on opacity {
                NumberAnimation { duration: row.panel ? ShellMotion.effects(0.8) : ShellMotion.duration(160) }
            }
            function submit() {
                if (row.name && !NetworkManager.busy) row.actions.join(row.name, key.text)
            }
            CFText {
                id: hint
                width: parent.width
                visible: row.retry
                font.family: row.family
                font.pixelSize: 11
                bottomPadding: 6
                color: "#ff6b6b"
                wrapMode: row.panel ? Text.NoWrap : Text.WordWrap
                elide: row.panel ? Text.ElideRight : Text.ElideNone
                text: (!row.panel && NetworkManager.failureMessage(row.name)) || I18n.tr("Mot de passe incorrect, réessayez")
            }
            TextField {
                id: key
                y: row.retry ? hint.height : 0
                width: parent.width - button.width - 8
                height: 32
                font.family: "SF Pro Text"
                font.pixelSize: 13
                echoMode: TextInput.Password
                placeholderText: I18n.tr("Mot de passe")
                renderType: TextRendering.at(Window.window?.devicePixelRatio ?? Screen.devicePixelRatio)
                color: row.panel ? Theme.ink(parent, false) : Theme.textPrimary
                placeholderTextColor: "#60ffffff"
                selectionColor: "#50ffffff"
                selectedTextColor: "white"
                Binding on padding { when: !row.panel; value: 8 }
                Binding on leftPadding { when: !row.panel; value: 11 }
                Binding on rightPadding { when: !row.panel; value: 11 }
                background: Rectangle {
                    radius: 8
                    color: Qt.rgba(1, 1, 1, 0.12)
                    border.color: row.retry ? Qt.rgba(1, 0.42, 0.42, 0.5) : Qt.rgba(1, 1, 1, 0.18)
                }
                onAccepted: parent.submit()
            }
            Rectangle {
                id: button
                x: parent.width - width
                y: key.y
                width: 72
                height: key.height
                radius: 8
                color: join.containsMouse ? Qt.rgba(0.15, 0.51, 1, 0.9) : Qt.rgba(0.11, 0.47, 1, 0.85)
                Behavior on color { ColorAnimation { duration: ShellMotion.duration(100) } }
                CFText {
                    anchors.centerIn: parent
                    text: I18n.tr("Joindre")
                    font.family: row.family
                    font.pixelSize: 13
                    font.weight: Font.DemiBold
                    color: row.panel ? Theme.ink(parent, false) : Theme.textPrimary
                }
                MouseArea {
                    id: join
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    hoverEnabled: !row.panel
                    function padActivate() { button.parent.submit() }
                    onClicked: padActivate()
                }
            }
        }
    }
}
