import qs.startup as Startup
import QtQuick.Window
import qs.services as RenderPolicy
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import qs.components
import qs.components.glass
import qs.services

Scope {
    id: root

    property bool opened: false
    signal closing()
    property string pendingDraft: ""
    property bool startVoice: false

    AiSession { id: savedSession }
    Loader { active: root.opened; sourceComponent: Viewing { of: AiConfig } }

    Presence {
        id: presence
        wanted: root.opened
        exitDuration: ShellMotion.fade()
    }

    Loader {
        active: presence.present
        sourceComponent: Component {
            PanelWindow {
    Binding on visible { when: Startup.Gate.pending; value: false }

                id: win
                mask: Region {x:0;y:32;width:win.width;height:root.opened ? Math.max(0,win.height-32):0}

                anchors.top:    true
                anchors.right:  true
                anchors.bottom: true
                anchors.left:   true

                WlrLayershell.namespace:     "quickshell:ai"
                WlrLayershell.keyboardFocus: root.opened ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
                WlrLayershell.layer:         WlrLayer.Overlay

                color:         "transparent"
                exclusiveZone: -1

                readonly property var pendingItem: conversation.tools.current

                property real showProgress: 0
                Behavior on showProgress {
                    NumberAnimation { duration: ShellMotion.fade(); easing.type: Easing.BezierSpline; easing.bezierCurve: ShellMotion.effectsCurve }
                }
                Connections {
                    target: root
                    function onOpenedChanged() { win.showProgress = root.opened ? 1 : 0 }
                }

                AiConversation {
                    id: conversation
                    session: savedSession
                    onReplyGrew: Qt.callLater(chatView.followTail)
                    onKeyNeeded: provider => Qt.callLater(function() { win.promptKeyFor(provider) })
                }

                AiSpeech {
                    id: speech
                    resultCallback: function(text) {
                        inputArea.text = (inputArea.text.length > 0 ? inputArea.text + " " : "") + text
                        inputArea.cursorPosition = inputArea.text.length
                    }
                    errorCallback: function(msg) { conversation.fail(msg) }
                }

                Component.onCompleted: {
                    win.showProgress = 1
                    Qt.callLater(function() {
                        if (root.pendingDraft) inputArea.text = root.pendingDraft
                        root.pendingDraft = ""
                        if (root.startVoice && root.opened) speech.start()
                        root.startVoice = false
                        inputArea.forceActiveFocus()
                    })
                }

                MouseArea {
                    anchors.fill: parent
                    onClicked: root.closing()
                }

                Item {
                    id: panelViewport
                    anchors.top:         parent.top
                    anchors.right:       parent.right
                    anchors.topMargin:   37
                    anchors.rightMargin: 10
                    width: 320
                    height: Math.min(panelCol.implicitHeight, parent.height - anchors.topMargin - 10)
                    z: 1
                    opacity: win.showProgress
                    scale: 0.95 + 0.05 * win.showProgress
                    transformOrigin: Item.TopRight

                    MouseArea {
                        anchors.fill: parent
                        onClicked: {}
                        onPressed:  function(mouse) { mouse.accepted = true }
                    }

                    ScrollView {
                        id: panelScroll
                        anchors.fill: parent
                        contentWidth: panelCol.width
                        contentHeight: panelCol.height
                        ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                        ScrollBar.vertical.policy:   ScrollBar.AsNeeded
                        clip: true

                        Column {
                            id: panelCol
                            width:   320
                            spacing: 6

                    ListView {
                        id: chatView
                        function followTail() { positionViewAtEnd() }
                        width:   parent.width
                        height:  contentHeight > 0 ? Math.min(contentHeight, 420) : 0
                        visible: height > 0
                        model:   conversation.entries
                        spacing: 6
                        clip:    true
                        ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }

                        footer: Item {
                            width:  chatView.width
                            height: conversation.loading ? 40 : 0
                            visible: conversation.loading

                            Row {
                                anchors.left: parent.left
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: 6

                                Image {
        // Keep icon textures above physical resolution without reducing the existing 64px budget.
        sourceSize: Qt.size(Math.max(1,Math.ceil(width*Screen.devicePixelRatio*2)), Math.max(1,Math.ceil(height*Screen.devicePixelRatio*2)))

                                    width: 18
                                    height: 18
                                    anchors.verticalCenter: parent.verticalCenter
                                    source: Qt.resolvedUrl(Quickshell.shellDir + "/assets/icons/settings-png/assistant-menubar.png")
                                    fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true

                                    SequentialAnimation on opacity {
 paused:running && !RenderPolicy.RenderingState.ambientAnimations

                                        running: conversation.loading
                                        loops:   Animation.Infinite
                                        NumberAnimation { to: 0.25; duration: 500; easing.type: Easing.InOutSine }
                                        NumberAnimation { to: 1.0;  duration: 500; easing.type: Easing.InOutSine }
                                    }
                                }

                                Text {
                                    text: I18n.tr("…")
                                    color: "#888"
                                    font.pixelSize: 18
                                    renderType: TextRendering.at(Window.window?.devicePixelRatio ?? Screen.devicePixelRatio)
                                    anchors.verticalCenter: parent.verticalCenter
                                }
                            }
                        }

                        onCountChanged: Qt.callLater(chatView.followTail)

                        delegate: MessageRow { width: chatView.width }
                    }

                    BoxGlass {
                        width:   parent.width
                        height:  win.pendingItem !== null ? confirmCol.implicitHeight + 20 : 0
                        visible: win.pendingItem !== null
                        radius:  14
                        color:   Qt.rgba(0.8, 0.4, 0.1, 0.18)
                        light:   Qt.rgba(1.0, 0.7, 0.3, 0.45)
                        lightDir: Qt.vector2d(0.0, -1.0)
                        rimStrength: 0.7
                        clip: true
                        Behavior on height { NumberAnimation { duration: ShellMotion.spatial(); easing.type: Easing.BezierSpline; easing.bezierCurve: ShellMotion.spatialCurve } }

                        Column {
                            id: confirmCol
                            readonly property string kind: win.pendingItem?.type || ""
                            anchors {
                                top: parent.top
                                left: parent.left
                                right: parent.right
                                topMargin: 10
                                leftMargin: 12
                                rightMargin: 12
                            }
                            spacing: 8

                            Row {
                                width: parent.width
                                spacing: 6

                                Text {
                                    text: {
                                        if (!win.pendingItem) return ""
                                        var t = win.pendingItem.type
                                        if (t === "run")   return I18n.tr("Exécuter")
                                        if (t === "read")  return "Lire le fichier"
                                        if (t === "write") return I18n.tr("Écrire (remplace le fichier)")
                                        if (t === "edit")  return I18n.tr("Modifier le fichier")
                                        return t
                                    }
                                    color: "#FFAA44"
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                    renderType: TextRendering.at(Window.window?.devicePixelRatio ?? Screen.devicePixelRatio)
                                }

                                Item { width: parent.width - 140; height: 1 }

                                Text {
                                    visible: conversation.tools.queue.length > 1
                                    text: I18n.tr("+") + (conversation.tools.queue.length - 1) + " en attente"
                                    color: "#CC8844"
                                    font.pixelSize: 10
                                    renderType: TextRendering.at(Window.window?.devicePixelRatio ?? Screen.devicePixelRatio)
                                }
                            }

                            PreviewFrame {
                                visible: confirmCol.kind === "run" || confirmCol.kind === "read"
                                height: command.implicitHeight + 12
                                SourceText {
                                    id: command
                                    anchors.fill: parent
                                    anchors.margins: 6
                                    text: win.pendingItem?.cmd || ""
                                    wrapMode: Text.Wrap
                                }
                            }

                            Column {
                                width: parent.width
                                visible: confirmCol.kind === "write" || confirmCol.kind === "edit"
                                spacing: confirmCol.kind === "write" ? 4 : 6

                                SourceText { text: win.pendingItem?.path || "" }
                                PreviewFrame {
                                    visible: confirmCol.kind === "write"
                                    height: Math.min(200, document.implicitHeight + 12)
                                    clip: true
                                    Flickable {
                                        anchors.fill: parent
                                        anchors.margins: 6
                                        clip: true
                                        contentHeight: document.implicitHeight
                                        ChangeText {
                                            id: document
                                            text: win.pendingItem?.newContent || ""
                                        }
                                    }
                                }

                                Repeater {
                                    model: confirmCol.kind === "edit" ? win.pendingItem.edits : []
                                    delegate: PreviewFrame {
                                        id: change
                                        required property var modelData
                                        height: comparison.implicitHeight + 12
                                        Column {
                                            id: comparison
                                            anchors.fill: parent
                                            anchors.margins: 6
                                            spacing: 3
                                            ChangeText {
                                                color: "#FF8888"
                                                text: I18n.tr("- ") + change.modelData.oldText
                                            }
                                            ChangeText { text: I18n.tr("+ ") + change.modelData.newText }
                                        }
                                    }
                                }
                            }

                            Row {
                                anchors.right: parent.right
                                spacing: 8
                                Decision {
                                    approve: false
                                    onChosen: conversation.tools.rejectCurrent()
                                }
                                Decision {
                                    approve: true
                                    busy: conversation.tools.busy
                                    onChosen: conversation.tools.approveCurrent()
                                }
                            }

                            Item { width: 1; height: 2 }
                        }
                    }

                    SlashMenu {
                        id: slashMenu
                        width: parent.width
                        anchors.horizontalCenter: parent.horizontalCenter
                        readonly property var choice: active ? items[selectedIndex] : null
                        onItemChosen: item => win.complete(item)

                        function move(delta) {
                            if (active && items.length)
                                selectedIndex = Math.max(0, Math.min(items.length - 1, selectedIndex + delta))
                        }

                        function refresh(line) {
                            active = line === "/" || AiCommands.isSlashCommand(line)
                            if (!active) return
                            items = AiCommands.suggest(line)
                            selectedIndex = 0
                            Qt.callLater(win.scrollToInput)
                        }
                    }

                    BoxGlass {
                        width:  parent.width
                        height: Math.min(inputArea.implicitHeight + 0, 160)
                        radius: 26
                        color:  Qt.rgba(1, 1, 1, inputArea.activeFocus ? 0.12 : 0.07)
                        light:  Qt.rgba(1, 1, 1, inputArea.activeFocus ? 0.50 : 0.28)
                        lightDir: Qt.vector2d(0.0, -1.0)
                        rimStrength: 0.6

                        RowLayout {
                            anchors { fill: parent; leftMargin: 6; rightMargin: 6 }
                            spacing: 4

                            Item {
                                Layout.preferredWidth: 34
                                Layout.fillHeight: true

                                Image {
        // Keep icon textures above physical resolution without reducing the existing 64px budget.
        sourceSize: Qt.size(Math.max(1,Math.ceil(width*Screen.devicePixelRatio*2)), Math.max(1,Math.ceil(height*Screen.devicePixelRatio*2)))

                                    anchors.centerIn: parent
                                    width: 22
                                    height: 22
                                    source: Qt.resolvedUrl(Quickshell.shellDir + "/assets/icons/settings-png/assistant-menubar.png")
                                    fillMode: Image.PreserveAspectFit; smooth: true; mipmap: true
                                }
                            }

                            ScrollView {
                                id: inputScroll
                                Layout.fillWidth: true
                                Layout.fillHeight: true
                                Layout.minimumWidth: 0
                                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                                ScrollBar.vertical.policy:   ScrollBar.AsNeeded
                                clip: true

                                TextArea {
                                    id: inputArea
                                    width:               inputScroll.width
                                    placeholderText:     conversation.loading ? I18n.tr("Thinking…") : (speech.recording ? I18n.tr("Écoute…") : I18n.tr("Ask AI… (/ pour les commandes)"))
                                    placeholderTextColor: "#555"
                                    color: Theme.ink(parent, false)
                                    background:          null
                                    font.pixelSize:      13
                                    renderType:          TextRendering.at(Window.window?.devicePixelRatio ?? Screen.devicePixelRatio)
                                    enabled:             !conversation.loading
                                    focus:               true
                                    wrapMode:            TextArea.Wrap
                                    padding:             0
                                    topPadding:          16
                                    bottomPadding:       16

                                    onTextChanged: slashMenu.refresh(text)
                                    Keys.onEscapePressed: {
                                        if (slashMenu.active) slashMenu.active = false
                                        else root.closing()
                                    }
                                    Keys.onUpPressed: slashMenu.move(-1)
                                    Keys.onDownPressed: slashMenu.move(1)
                                    Keys.onTabPressed: {
                                        if (slashMenu.choice) win.complete(slashMenu.choice)
                                    }
                                    Keys.onReturnPressed: event => win.acceptInput(event.modifiers)
                                }
                            }

                            Item {
                                Layout.preferredWidth: 34
                                Layout.fillHeight: true

                                Rectangle {
                                    anchors.centerIn: parent
                                    width: 26; height: 26; radius: 13
                                    color: speech.recording ? Qt.rgba(0.9, 0.2, 0.2, 0.55)
                                         : speech.transcribing ? Qt.rgba(1,1,1, 0.14)
                                         : Qt.rgba(1,1,1, micMa.containsMouse ? 0.14 : 0.07)
                                    Behavior on color { ColorAnimation { duration: 100 } }
                                    SequentialAnimation on scale {
 paused:running && !RenderPolicy.RenderingState.ambientAnimations

                                        running: speech.recording
                                        loops: Animation.Infinite
                                        NumberAnimation { to: 1.15; duration: 500; easing.type: Easing.InOutSine }
                                        NumberAnimation { to: 1.0;  duration: 500; easing.type: Easing.InOutSine }
                                    }
                                    Shape {
                                        anchors.centerIn: parent
                                        width: 16
                                        height: 16
                                        visible: !speech.transcribing
                                        preferredRendererType: Shape.CurveRenderer
                                        ShapePath {
                                            fillColor: speech.recording ? "#FFFFFF" : "#888888"
                                            strokeWidth: -1
                                            PathSvg { path: "M8,0.5 C9.66,0.5 11,1.84 11,3.5 L11,7.5 C11,9.16 9.66,10.5 8,10.5 C6.34,10.5 5,9.16 5,7.5 L5,3.5 C5,1.84 6.34,0.5 8,0.5 Z M3,7 L4,7 C4,9.76 6.24,12 9,11.9 C11.6,11.8 13,9.5 13,7 L14,7 C14,10.14 11.64,12.73 8.6,13.08 L8.6,15 L11,15 L11,16 L5,16 L5,15 L7.4,15 L7.4,13.08 C4.36,12.72 2,10.08 2,7 L3,7 Z" }
                                        }
                                    }
                                    Text {
                                        anchors.centerIn: parent
                                        visible: speech.transcribing
                                        text: I18n.tr("…")
                                        color: "#888"
                                        font.pixelSize: 13
                                        renderType: TextRendering.at(Window.window?.devicePixelRatio ?? Screen.devicePixelRatio)
                                    }
                                    MouseArea {
                                        id: micMa
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        enabled: !speech.transcribing
                                        onClicked: speech.recording ? speech.stop() : speech.start()
                                    }
                                }
                            }
                        }
                    }


                        }
                    }
                }

                function scrollToInput() {
                    const bar = panelScroll.ScrollBar.vertical
                    bar.position = 1 - bar.size
                }

                function submit(line) {
                    inputArea.text = ""
                    slashMenu.active = false
                    conversation.send(line)
                }

                function editCommand(line) {
                    // A changed value already refreshes the suggestions via onTextChanged.
                    if (inputArea.text === line) slashMenu.refresh(line)
                    else inputArea.text = line
                    inputArea.cursorPosition = inputArea.length
                }

                function complete(item) {
                    if (item.nonInsertable) return
                    const line = inputArea.text
                    if (item.submitNow) return submit(line.trim())
                    const prefix = /\s$/.test(line) ? line : line.slice(0, line.lastIndexOf(" ") + 1)
                    const result = (prefix || "/") + item.value
                    if (item.terminal) submit(result)
                    else editCommand(result + (item.insertSuffix ?? " "))
                }

                function acceptInput(modifiers) {
                    const choice = slashMenu.choice
                    const line = inputArea.text.trim()
                    if (choice) {
                        if (choice.nonInsertable) return
                        if (choice.freeform && AiCommands.isSlashCommand(line) && AiCommands.validate(line).ok)
                            submit(line)
                        else complete(choice)
                        return
                    }
                    if (modifiers & Qt.ShiftModifier) return inputArea.insert(inputArea.cursorPosition, "\n")
                    if (!line || conversation.loading) return
                    if (!AiCommands.isSlashCommand(line) || AiCommands.validate(line).ok) submit(line)
                }

                function promptKeyFor(providerId) {
                    editCommand("/key set " + providerId + " ")
                    inputArea.forceActiveFocus()
                }

                GlassBackdrop { element: "ai" }
            }
        }
    }

    component MessageRow: Item {
        id: row
        required property string role
        required property string content
        readonly property bool outgoing: role === "user"
        readonly property bool tool: role === "tool"
        readonly property int limit: Math.floor(width * 0.8)
        height: surface.height + 4

        BoxGlass {
            id: surface
            anchors.right: row.outgoing ? row.right : undefined
            anchors.left: row.outgoing ? undefined : row.left
            width: row.tool ? row.width : Math.min(row.limit, body.implicitWidth + 24)
            height: body.implicitHeight + 16
            radius: 14
            rimStrength: 0.7
            lightDir: Qt.vector2d(row.outgoing ? -1 : 1, -1)
            light: row.outgoing ? Qt.rgba(0.5, 0.75, 1, 0.55) : Qt.rgba(1, 1, 1, 0.25)
            color: row.outgoing ? Qt.rgba(0.15, 0.38, 0.90, 0.45) : Qt.rgba(1, 1, 1, row.tool ? 0.03 : 0.07)

            TextEdit {
                id: body
                anchors.fill: parent
                anchors.margins: 8
                anchors.leftMargin: 12
                anchors.rightMargin: 12
                width: row.limit - 24
                text: row.content
                textFormat: TextEdit.MarkdownText
                readOnly: true
                selectByMouse: true
                selectionColor: "#3B6FCC"
                selectedTextColor: "white"
                wrapMode: TextEdit.WrapAtWordBoundaryOrAnywhere
                font.pixelSize: 13
                color: Theme.ink(surface, false)
                renderType: TextRendering.at(Window.window?.devicePixelRatio ?? Screen.devicePixelRatio)
            }
        }
    }

    component PreviewFrame: Rectangle {
        width: parent.width
        radius: 8
        color: Qt.rgba(0, 0, 0, 0.35)
    }

    component SourceText: Text {
        font.family: "SF Mono"
        font.pixelSize: 12
        color: "#FFDD88"
        renderType: TextRendering.at(Window.window?.devicePixelRatio ?? Screen.devicePixelRatio)
    }

    component ChangeText: SourceText {
        width: parent.width
        font.pixelSize: 11
        color: "#88DD88"
        wrapMode: Text.Wrap
    }

    component Decision: Rectangle {
        id: button
        required property bool approve
        property bool busy: false
        signal chosen()

        width: approve ? 80 : 72
        height: 28
        radius: height / 2
        opacity: busy ? 0.5 : 1
        color: approve ? Qt.rgba(0.9, 0.5, 0.1, pointer.containsMouse ? 0.75 : 0.55)
                       : Qt.rgba(1, 1, 1, pointer.containsMouse ? 0.18 : 0.10)
        Behavior on color { ColorAnimation { duration: 100 } }
        Text {
            anchors.centerIn: parent
            text: button.busy ? "…" : button.approve ? I18n.tr("Approuver") : I18n.tr("Rejeter")
            font.pixelSize: 12
            font.weight: button.approve ? Font.Medium : Font.Normal
            color: button.approve ? "white" : "#CCCCCC"
            renderType: TextRendering.at(Window.window?.devicePixelRatio ?? Screen.devicePixelRatio)
        }
        MouseArea {
            id: pointer
            anchors.fill: parent
            enabled: !button.busy
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: button.chosen()
        }
    }
}
