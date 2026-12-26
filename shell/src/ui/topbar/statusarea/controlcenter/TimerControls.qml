pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services

Item {
    id: root
    signal back()
    implicitHeight: activeTimer ? 286 : setup.implicitHeight + setup.anchors.topMargin
    readonly property bool activeTimer: TimerState.totalMs > 0
    readonly property color ink: Theme.ink(root, false)
    readonly property int durationMs: ((hours.value * 60 + minutes.value) * 60 + seconds.value) * 1000
    function selectDuration(ms) {
        const s = Math.round(ms / 1000)
        hours.value = Math.trunc(s / 3600)
        minutes.value = Math.trunc(s / 60) % 60
        seconds.value = s % 60
    }
    component DurationField: Rectangle {
        id: field
        required property string unit
        property int maximum: 59
        property int value: 0
        function step(delta) { value = (value + delta + maximum + 1) % (maximum + 1) }
        Layout.fillWidth: true
        Layout.preferredHeight: 76
        radius: 17
        color: Qt.alpha(root.ink, editor.activeFocus ? 0.15 : 0.075)
        border.color: editor.activeFocus ? Theme.accent : "transparent"
        TextInput {
            id: editor
            anchors.horizontalCenter: parent.horizontalCenter
            y: 8
            width: parent.width - 8
            horizontalAlignment: TextInput.AlignHCenter
            color: root.ink
            selectionColor: Theme.accent
            font.pixelSize: 32
            font.weight: Font.Medium
            font.features: {"tnum": 1}
            maximumLength: 2
            Accessible.name: field.unit
            activeFocusOnTab: true
            validator: IntValidator { bottom: 0; top: field.maximum }
            text: String(field.value).padStart(2, "0")
            onActiveFocusChanged: if (activeFocus) selectAll()
            onTextEdited: field.value = Math.min(field.maximum, Number(text) || 0)
            onEditingFinished: text = Qt.binding(() => String(field.value).padStart(2, "0"))
            Keys.onUpPressed: field.step(1)
            Keys.onDownPressed: field.step(-1)
        }
        WheelHandler { onWheel: event => field.step(event.angleDelta.y > 0 ? 1 : -1) }
        CFText {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 51
            color: root.ink
            opacity: 0.72
            font.pixelSize: 12
            text: field.unit
        }
    }
    Rectangle {
        width: 30; height: 30; radius: 15
        color: Qt.alpha(root.ink, backArea.containsMouse ? 0.16 : 0.09)
        GalleryPngIcon { anchors.centerIn: parent; iconName: "back"; rotation: 180; size: 16; foreground: root.ink }
        MouseArea {
            id: backArea
            objectName: "timer-back"
            anchors.fill: parent
            hoverEnabled: true
            Accessible.role: Accessible.Button
            Accessible.name: I18n.tr("Back")
            onClicked: root.back()
        }
    }
    CFText {
        anchors.horizontalCenter: parent.horizontalCenter
        y: 5
        font.pixelSize: 16
        font.weight: Font.DemiBold
        text: I18n.tr("Timer")
        color: root.ink
    }
    ColumnLayout {
        id: setup
        visible: !root.activeTimer
        anchors.fill: parent
        anchors.topMargin: 44
        spacing: 10
        RowLayout {
            Layout.fillWidth: true
            spacing: 6
            DurationField { id: hours; maximum: 99; unit: "h" }
            DurationField { id: minutes; value: 5; unit: "min" }
            DurationField { id: seconds; unit: "s" }
        }
        RowLayout {
            Layout.fillWidth: true
            spacing: 5
            Repeater {
                model: [1, 5, 10, 15, 30]
                ClockButton {
                    required property int modelData
                    Layout.fillWidth: true
                    Layout.preferredWidth: 1
                    Layout.preferredHeight: 32
                    radius: 16
                    primary: root.durationMs === modelData * 60000
                    text: modelData + "m"
                    onActivated: root.selectDuration(modelData * 60000)
                }
            }
        }
        CFText {
            visible: TimerState.recent.length > 0
            text: I18n.tr("Recent")
            font.pixelSize: 12
            font.weight: Font.Medium
            color: root.ink
            opacity: 0.72
        }
        RowLayout {
            visible: TimerState.recent.length > 0
            Layout.fillWidth: true
            Repeater {
                model: TimerState.recent
                ClockButton {
                    required property double modelData
                    Layout.fillWidth: true
                    Layout.preferredHeight: 30
                    Layout.preferredWidth: 1
                    radius: 15
                    text: TimerState.formatRemaining(modelData)
                    onActivated: root.selectDuration(modelData)
                }
            }
        }

        ClockButton {
            objectName: "timer-start"
            Layout.topMargin: 6
            Layout.fillWidth: true
            Layout.preferredHeight: 40
            enabled: root.durationMs > 0
            opacity: enabled ? 1 : 0.4
            radius: 20
            primary: true
            text: I18n.tr("Start")
            onActivated: TimerState.start(root.durationMs)
        }
    }
    Item {
        visible: root.activeTimer
        anchors.fill: parent
        anchors.topMargin: 40
        TimerProgress {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width, parent.height - 52)
            height: width
            weight: 5
            CFText {
                anchors.centerIn: parent
                width: parent.width - 28
                horizontalAlignment: Text.AlignHCenter
                font.pixelSize: 40
                font.weight: Font.Medium
                font.features: {"tnum": 1}
                minimumPixelSize: 20
                fontSizeMode: Text.HorizontalFit
                color: root.ink
                text: TimerState.firing ? I18n.tr("Done") : TimerState.formatRemaining(TimerState.remainingMs)
            }
        }
        RowLayout {
            anchors.bottom: parent.bottom
            width: parent.width
            spacing: 5
            ClockButton {
                Layout.fillWidth: true; Layout.preferredWidth: 1; Layout.preferredHeight: 35
                radius: 18
                objectName: "timer-cancel"
                text: TimerState.firing ? I18n.tr("OK") : I18n.tr("Cancel")
                onActivated: TimerState.cancel()
            }
            ClockButton {
                Layout.fillWidth: true; Layout.preferredWidth: 1; Layout.preferredHeight: 35
                radius: 18
                objectName: "timer-restart"
                text: I18n.tr("Restart")
                onActivated: TimerState.start(TimerState.totalMs)
            }
            ClockButton {
                Layout.fillWidth: true; Layout.preferredWidth: 1; Layout.preferredHeight: 35
                radius: 18
                objectName: "timer-pause"
                visible: !TimerState.firing
                primary: true
                text: TimerState.running ? I18n.tr("Pause") : I18n.tr("Resume")
                onActivated: TimerState.running ? TimerState.pause() : TimerState.resume()
            }
        }
    }
}
