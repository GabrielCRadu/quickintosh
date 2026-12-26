//@ pragma AppId org.quickintosh.Installer
pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import qs.components
import qs.services
import qs.ui.installer.pages

FloatingWindow {
    id: root
    title: I18n.tr("Installateur Quickintosh")
    color: "transparent"
    minimumSize: Qt.size(600, 360)
    implicitHeight: 620
    implicitWidth: 900
    visible: true

    // Each route owns its translated title, artwork and lazy page factory.
    component Route: QtObject {
        required property string key
        required property string name
        required property string icon
        required property Component page
        readonly property bool matches: name.toLowerCase().includes(root.filter)
    }
    readonly property list<Route> routes: [
        Route {
            key: "InstallPage"
            name: I18n.tr("Installation")
            icon: "settings/launchpad.svg"
            page: Component { InstallPage {} }
        },
        Route {
            key: "DependenciesPage"
            name: I18n.tr("Dépendances")
            icon: "settings/widgets.svg"
            page: Component { DependenciesPage {} }
        },
        Route {
            key: "UpdatesPage"
            name: I18n.tr("Mises à jour")
            icon: "settings/update.svg"
            page: Component { UpdatesPage {} }
        },
        Route {
            key: "DoctorPage"
            name: I18n.tr("Diagnostic")
            icon: "settings/accessibility.svg"
            page: Component { DoctorPage {} }
        },
        Route {
            key: "ToolsPage"
            name: I18n.tr("Outils")
            icon: "settings/general.svg"
            page: Component { ToolsPage {} }
        },
        Route {
            key: "UninstallPage"
            name: I18n.tr("Désinstaller")
            icon: "settings/dock.svg"
            page: Component { UninstallPage {} }
        },
        Route {
            key: "AboutPage"
            name: I18n.tr("À propos")
            icon: "settings/dialogs.svg"
            page: Component { AboutPage {} }
        }
    ]
    readonly property string filter: _searchField.text.toLowerCase()
    property int currentIndex: 0
    readonly property Route currentItem: routes[currentIndex]
    property var previous: []
    property var upcoming: []
    readonly property bool canGoBack: previous.length > 0
    readonly property bool canGoForward: upcoming.length > 0

    function lookup(key) {
        return routes.findIndex(route => route.key === key)
    }
    function navigateTo(index) {
        if (!Number.isInteger(index) || !routes[index] || currentIndex === index) return
        previous = previous.concat(currentIndex)
        upcoming = []
        currentIndex = index
    }
    function navigateBack() {
        if (!canGoBack) return
        upcoming = upcoming.concat(currentIndex)
        currentIndex = previous[previous.length - 1]
        previous = previous.slice(0, -1)
    }
    function navigateForward() {
        if (!canGoForward) return
        previous = previous.concat(currentIndex)
        currentIndex = upcoming[upcoming.length - 1]
        upcoming = upcoming.slice(0, -1)
    }
    Connections {
        target: InstallerState
        function onPageRequested(page) { root.navigateTo(root.lookup(page)) }
    }
    Connections {
        target: Quickshell
        function onReloadCompleted() { Quickshell.watchFiles = false }
    }
    Component.onCompleted: {
        Theme.applyToCompositor = false
        Quickshell.watchFiles = false
        const initial = lookup(Quickshell.env("QUICKINTOSH_INSTALLER_PAGE"))
        if (initial >= 0) currentIndex = initial
        InstallerState.runPlan()
    }

    component MoveArea: Item {
        anchors.fill: parent
        DragHandler {
            target: null
            onActiveChanged: if (active) root.startSystemMove()
        }
        TapHandler { onDoubleTapped: controls.toggleMaximize() }
    }
    component Shadow: Rectangle {
        required property Rectangle panel
        anchors.fill: panel
        radius: panel.radius - anchors.margins
        color: Theme.shadow
    }
    component HistoryButton: Item {
        id: button
        required property bool back
        width: parent.width / 2 - (back ? 0 : 1)
        height: parent.height
        readonly property bool available: back ? root.canGoBack : root.canGoForward
        CFVI {
            size: 14
            gray: !button.available
            icon: button.back ? "chevron-left-bold.svg" : "chevron-right-bold.svg"
            anchors.centerIn: parent
        }
        MouseArea {
            anchors.fill: parent
            enabled: button.available
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: button.back ? root.navigateBack() : root.navigateForward()
        }
    }
    component Destination: Rectangle {
        id: entry
        required property int modelData
        readonly property Route route: root.routes[modelData]
        readonly property bool chosen: route === root.currentItem
        visible: route.matches
        implicitHeight: 36
        Layout.fillWidth: true
        radius: 8
        color: chosen ? Theme.accent : hit.containsMouse ? Theme.fillHover : "transparent"
        Behavior on color { ColorAnimation { duration: ShellMotion.duration(100) } }
        Item {
            x: 8; width: 24; height: 24
            anchors.verticalCenter: parent.verticalCenter
            CFVI {
                icon: entry.route.icon
                colorized: false
                size: 22
                anchors.centerIn: parent
            }
        }
        CFText {
            anchors.verticalCenter: parent.verticalCenter
            x: 40
            width: parent.width - x - 8
            font.pixelSize: 14
            text: entry.route.name
            elide: Text.ElideRight
            color: entry.chosen ? Theme.onAccent : Theme.textPrimary
        }
        MouseArea {
            id: hit
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            anchors.fill: entry
            onClicked: root.navigateTo(entry.modelData)
        }
    }
    component Section: ColumnLayout {
        id: group
        required property var members
        property string heading: ""
        visible: members.some(i => root.routes[i].matches)
        Layout.fillWidth: true
        spacing: 2
        CFText {
            visible: group.heading.length > 0
            text: group.heading
            gray: true
            font { pixelSize: 11; weight: Font.Bold }
            Layout.leftMargin: 10
            Layout.bottomMargin: 4
        }
        Repeater { model: group.members; delegate: Destination {} }
    }

    Shortcut { sequence: "F11"; autoRepeat: false; onActivated: controls.toggleMaximize() }
    Rectangle {
        id: _windowCard
        color: Theme.window
        anchors.fill: parent
        clip: true
        Shadow { panel: sidebar; anchors.margins: -6 }
        Rectangle {
            id: sidebar
            x: 12; y: 12
            height: parent.height - 24
            width: 240
            radius: 18
            border { width: 1; color: Theme.panelRim }
            clip: true
            color: Theme.panel
            Item {
                x: 16; y: 16
                width: parent.width - x
                height: 24
                MoveArea {}
                WindowControls {
                    id: controls
                    window: root
                    anchors.verticalCenter: parent.verticalCenter
                    onCloseRequested: Qt.quit()
                }
            }
            Rectangle {
                id: searchBox
                x: 12; y: 56
                width: parent.width - 2 * x
                height: 34
                color: Theme.fillSubtle
                radius: 17
                RowLayout {
                    x: 10
                    width: parent.width - 2 * x
                    height: parent.height
                    spacing: 6
                    CFVI { size: 13; gray: true; icon: "search.svg" }
                    TextInput {
                        id: _searchField
                        Layout.fillWidth: true
                        selectByMouse: true
                        clip: true
                        font.pixelSize: 13
                        color: Theme.textPrimary
                        CFText {
                            visible: !_searchField.length
                            text: I18n.tr("Rechercher")
                            gray: true
                            font.pixelSize: 13
                            anchors.verticalCenter: parent.verticalCenter
                        }
                    }
                }
            }
            ScrollView {
                id: scroll
                anchors.top: searchBox.bottom
                anchors.topMargin: 16
                anchors.bottom: parent.bottom
                width: parent.width
                clip: true
                ScrollBar.horizontal.policy: ScrollBar.AlwaysOff
                ScrollBar.vertical.policy: ScrollBar.AlwaysOff
                ColumnLayout {
                    x: 12
                    width: scroll.width - 2 * x
                    spacing: 4
                    Section { members: [0, 1] }
                    Section { members: [2, 3, 4, 5]; heading: I18n.tr("Maintenance"); Layout.topMargin: 16 }
                    Section { members: [6]; Layout.topMargin: 16 }
                }
            }
        }
        Item {
            x: sidebar.width + 44; y: 20
            width: parent.width - x - 20
            height: parent.height - 2 * y
            RowLayout {
                id: titleBar
                width: parent.width
                spacing: 12
                Item {
                    implicitWidth: 76; implicitHeight: 32
                    Shadow { panel: history; anchors.margins: -4 }
                    Rectangle {
                        id: history
                        anchors.fill: parent
                        radius: 16
                        color: Theme.fillControl
                        border { width: 1; color: Theme.controlRim }
                        Row {
                            anchors.fill: parent
                            HistoryButton { back: true }
                            Rectangle {
                                width: 1; height: 18
                                color: Theme.separator
                                anchors.verticalCenter: parent.verticalCenter
                            }
                            HistoryButton { back: false }
                        }
                    }
                }
                CFText {
                    Layout.fillWidth: true
                    color: Theme.textPrimary
                    elide: Text.ElideRight
                    font { pixelSize: 22; weight: Font.Bold }
                    text: root.currentItem.name
                    MoveArea {}
                }
            }
            Loader {
                y: titleBar.height + 16
                width: parent.width
                height: parent.height - y
                sourceComponent: root.currentItem.page
            }
        }
    }
}
