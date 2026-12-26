import qs.services as RenderPolicy
import QtQuick
import QtQuick.Layouts
import qs.services

ListWidgetBase {
    id: root
    multiline: false
    accent: "#0a84ff"
    emptyMessage: I18n.tr("Nothing to do")
    entries: widgetData?.tasksCompleted === false ? TasksState.pending
                                                 : TasksState.pending.concat(TasksState.done)
    onEditorRequested: adding ? closeEditor() : openEditor()

    function openEditor() {
        adding = true
        newInput.forceActiveFocus()
        WidgetState.typing = true
    }

    function closeEditor() {
        adding = false
        newInput.text = ""
        WidgetState.typing = false
    }

    function commit() {
        TasksState.addTask(newInput.text)
        newInput.text = ""
    }

    title: I18n.tr("Tasks")
    pendingCount: TasksState.pending.length

    form: Item {
        anchors.fill: parent
        clip: true
        opacity: root.adding ? 1 : 0

        Behavior on opacity { NumberAnimation { duration:RenderPolicy.ShellMotion.duration(220) } }

        Rectangle {
            id: newCircle
            width: 16 * root.k
            height: width
            radius: width / 2
            anchors.verticalCenter: parent.verticalCenter
            color: "transparent"
            border.width: 1.5
            border.color: root.look.secondary
        }

        TextInput {
            id: newInput
            onActiveFocusChanged: if (!activeFocus && root.adding) root.closeEditor()
            anchors.left: newCircle.right
            anchors.leftMargin: 8 * root.k
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            clip: true
            color: root.look.primary
            selectByMouse: false
            font.pixelSize: 13 * root.k
            font.family: root.bodyFont
            renderType: Text.CurveRendering
            onAccepted: root.commit()
            Keys.onEscapePressed: root.closeEditor()

            Text {
                visible: newInput.text === "" && !newInput.preeditText
                text: I18n.tr("New Task")
                color: root.look.tertiary
                font: newInput.font
                renderType: Text.CurveRendering
            }
        }
    }

    rowDelegate: RowLayout {
        id: taskRow
        required property var modelData
        Layout.fillWidth: true
        spacing: 8 * root.k

        HoverHandler { id: rowHover }

        Rectangle {
            id: tick
            Layout.preferredWidth: 16 * root.k
            Layout.preferredHeight: 16 * root.k
            radius: width / 2
            readonly property bool checked: taskRow.modelData.done
            property real fill: tick.checked ? 1 : 0
            property real press: 0
            color: Qt.rgba(root.accent.r, root.accent.g, root.accent.b, tick.fill)
            border.width: 1.5
            border.color: tick.checked ? root.accent : root.look.secondary
            scale: 1 - 0.18 * tick.press

            Behavior on fill { NumberAnimation { duration:RenderPolicy.ShellMotion.duration(420); easing.type: Easing.OutBack; easing.overshoot: 2.4 } }
            Behavior on border.color { ColorAnimation { duration:RenderPolicy.ShellMotion.duration(300) } }

            SequentialAnimation {
                id: tickPop
                NumberAnimation { target: tick; property: "press"; to: 1; duration:RenderPolicy.ShellMotion.duration(90); easing.type: Easing.OutCubic }
                NumberAnimation { target: tick; property: "press"; to: 0; duration:RenderPolicy.ShellMotion.duration(420); easing.type: Easing.OutBack; easing.overshoot: 3.0 }
            }

            Canvas {
                anchors.centerIn: parent
                width: 11 * root.k
                height: width
                property real draw: tick.fill
                onDrawChanged: requestPaint()
                onWidthChanged: requestPaint()
                onPaint: {
                    var c = getContext("2d")
                    c.reset()
                    if (draw <= 0.01) return
                    var s = width / 11
                    c.scale(s, s)
                    c.strokeStyle = "white"
                    c.lineWidth = 1.9
                    c.lineCap = "round"
                    c.lineJoin = "round"
                    var p = [[1.6, 5.6], [4.3, 8.4], [9.4, 2.6]]
                    var d = Math.max(0, Math.min(1, (draw - 0.15) / 0.85))
                    c.beginPath()
                    c.moveTo(p[0][0], p[0][1])
                    var t1 = Math.min(1, d / 0.4)
                    c.lineTo(p[0][0] + (p[1][0] - p[0][0]) * t1, p[0][1] + (p[1][1] - p[0][1]) * t1)
                    if (d > 0.4) {
                        var t2 = (d - 0.4) / 0.6
                        c.lineTo(p[1][0] + (p[2][0] - p[1][0]) * t2, p[1][1] + (p[2][1] - p[1][1]) * t2)
                    }
                    c.stroke()
                }
            }

            MouseArea {
                anchors.fill: parent
                anchors.margins: -4
                cursorShape: Qt.PointingHandCursor
                onClicked: padActivate()
                function padActivate() {
                    tickPop.restart()
                    TasksState.toggleTask(taskRow.modelData.id)
                }
            }
        }

        Text {
            Layout.fillWidth: true
            text: taskRow.modelData.text
            elide: Text.ElideRight
            font.strikeout: taskRow.modelData.done
            color: taskRow.modelData.done ? root.look.secondary : root.look.primary
            font.pixelSize: 13 * root.k
            font.family: root.bodyFont
            renderType: Text.CurveRendering
        }

        Text {
            text: I18n.tr("×")
            opacity: rowHover.hovered ? 1 : 0
            color: delArea.containsMouse ? "#ff453a" : root.look.tertiary
            font.pixelSize: 15 * root.k
            font.family: root.bodyFont
            renderType: Text.CurveRendering

            Behavior on opacity { NumberAnimation { duration:RenderPolicy.ShellMotion.duration(140) } }

            MouseArea {
                id: delArea
                anchors.fill: parent
                anchors.margins: -5
                enabled: rowHover.hovered
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: padActivate()
                function padActivate() { TasksState.removeTask(taskRow.modelData.id) }
            }
        }
    }
}
