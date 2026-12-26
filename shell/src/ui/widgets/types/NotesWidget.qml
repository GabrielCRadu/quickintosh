import qs.services as RenderPolicy
import QtQuick
import QtQuick.Layouts
import qs.services

ListWidgetBase {
    id: root
    multiline: true
    accent: "#ffd60a"
    emptyMessage: I18n.tr("No Notes")
    entries: NotesState.notes
    onEditorRequested: adding ? closeEditor() : openEditor()

    function openEditor() {
        adding = true
        editor.forceActiveFocus()
        WidgetState.typing = true
    }

    function closeEditor() {
        adding = false
        editor.text = ""
        WidgetState.typing = false
    }

    function commit() {
        NotesState.addNote(editor.text)
        closeEditor()
    }

    title: I18n.tr("Notes")
    badge: Rectangle {
        anchors.fill: parent
        radius: 5 * root.k
        color: root.accent

        Rectangle {
            x: 3 * root.k
            y: 4 * root.k
            width: 12 * root.k
            height: 1.6 * root.k
            color: "#ffffff"
        }
    }

    form: Rectangle {
        anchors.fill: parent
        radius: 10 * root.k
        color: root.look.surface
        border.width: editor.activeFocus ? 1 : 0
        border.color: root.accent
        clip: true

        Flickable {
            id: editorScroll
            anchors.fill: parent
            anchors.margins: 8
            contentWidth: width
            contentHeight: editor.implicitHeight
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            TextEdit {
                id: editor
                onActiveFocusChanged: if (!activeFocus && root.adding) root.commit()
                width: editorScroll.width
                wrapMode: TextEdit.WrapAnywhere
                color: root.look.primary
                selectedTextColor: "#000000"
                selectionColor: "#ffd60a"
                font { family: root.bodyFont; pixelSize: root.k * 13 }
                renderType: Text.CurveRendering
                onCursorRectangleChanged: {
                    if (editor.cursorRectangle.y < editorScroll.contentY)
                        editorScroll.contentY = editor.cursorRectangle.y
                    else if (editor.cursorRectangle.y + editor.cursorRectangle.height > editorScroll.contentY + editorScroll.height)
                        editorScroll.contentY = editor.cursorRectangle.y + editor.cursorRectangle.height - editorScroll.height
                }
                Keys.onPressed: function(event) {
                    if (event.key === Qt.Key_Escape) {
                        root.closeEditor()
                        event.accepted = true
                    } else if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                        root.commit()
                        event.accepted = true
                    }
                }

                Text {
                    visible: editor.text === "" && !editor.preeditText
                    text: I18n.tr("New note…")
                    color: root.look.tertiary
                    font: editor.font
                    renderType: Text.CurveRendering
                }
            }
        }
    }

    rowDelegate: Item {
        id: row
        required property var modelData
        required property int index
        Layout.fillWidth: true
        Layout.preferredHeight: noteText.implicitHeight + 9 * root.k

        Rectangle {
            visible: row.index > 0
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.top: parent.top
            height: 1
            color: root.look.divider
        }

        HoverHandler { id: rowHover }

        Text {
            id: noteText
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.rightMargin: 20 * root.k
            anchors.bottom: parent.bottom
            text: row.modelData.text
            wrapMode: Text.WrapAnywhere
            maximumLineCount: root.size === "s" ? 5 : (root.size === "m" ? 2 : 3)
            elide: Text.ElideRight
            lineHeight: 1.12
            color: root.look.primary
            font.pixelSize: 13 * root.k
            font.family: root.bodyFont
            renderType: Text.CurveRendering
        }

        Text {
            id: removeButton
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            text: I18n.tr("\u00D7")
            opacity: rowHover.hovered ? 1 : 0
            color: removeArea.containsMouse ? "#ff453a" : root.look.tertiary
            font.pixelSize: 15 * root.k
            font.family: root.bodyFont
            renderType: Text.CurveRendering

            Behavior on opacity { NumberAnimation { duration:RenderPolicy.ShellMotion.duration(140) } }

            MouseArea {
                id: removeArea
                anchors.fill: parent
                anchors.margins: -5
                enabled: rowHover.hovered
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: padActivate()
                function padActivate() { NotesState.removeNote(row.modelData.id) }
            }
        }
    }
}
