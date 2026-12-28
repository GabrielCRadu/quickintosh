import qs.services as RenderPolicy
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Services.SystemTray as TrayService
import qs.components
import qs.services

RowLayout {
    id: root
    spacing: 4

    property var hostWindow: null
    property bool expanded: false
    readonly property bool revealOnArrowOnly:ShellConfig.options.topbar.trayOnArrowOnly
    onRevealOnArrowOnlyChanged:expanded=false
    onHasOverflowChanged:if(!hasOverflow)expanded=false
    property real maxWidth: 200

    readonly property int iconSlotWidth: MenuBarMetrics.controlButtonWidth + spacing
    readonly property var allItems: TrayService.SystemTray.items.values.filter(item=>!/kde.?connect/i.test([item.id,item.title,item.iconName].join(' ')))
    // Applications in the background without a tray icon come after the others.
    readonly property var backgroundApps: BackgroundApps.apps
    readonly property int count: allItems.length + backgroundApps.length
    // Every icon stays on the bar while there is room; the arrow then holds all of them.
    readonly property bool hasOverflow: count>0 && (root.revealOnArrowOnly || count*iconSlotWidth-spacing>maxWidth)
    readonly property var visibleItems: root.hasOverflow ? [] : root.allItems
    readonly property var overflowItems: root.hasOverflow ? root.allItems : []

    Repeater {
        // Keeps the icons that stay. A new list would build all of them again, for every title that changes.
        model: ScriptModel { values: root.visibleItems }
        delegate: SysTrayItem {
            required property var modelData
            item: modelData
            hostWindow: root.hostWindow
        }
    }

    Repeater {
        model: ScriptModel { values: root.hasOverflow ? [] : root.backgroundApps }
        delegate: BackgroundAppIcon {
            required property var modelData
            app: modelData
            hostWindow: root.hostWindow
        }
    }

    Flickable {
        id: overflowClip
        objectName: "system-tray-overflow"
        clip: true
        // Icons beyond the free space are reached with the wheel or by dragging.
        contentWidth: overflowRow.implicitWidth
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentWidth > width
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            orientation: Qt.Vertical
            onWheel: event => overflowClip.contentX = Math.max(0, Math.min(overflowClip.contentWidth - overflowClip.width,
                overflowClip.contentX - (event.pixelDelta.y || event.angleDelta.y / 4)))
        }
        visible: root.expanded || overflowClip.Layout.preferredWidth > 0
        Layout.alignment: Qt.AlignVCenter
        implicitHeight: overflowRow.implicitHeight
        Layout.preferredWidth: root.expanded ? Math.min(overflowRow.implicitWidth, root.maxWidth - chevronBtn.width - root.spacing) : 0

        Behavior on Layout.preferredWidth {
            NumberAnimation {
                duration:RenderPolicy.ShellMotion.duration(220)
                easing.type: Easing.OutCubic
            }
        }

        RowLayout {
            id: overflowRow
            spacing: 4
            height: overflowClip.height

            Repeater {
                model: ScriptModel { values: root.overflowItems }
                delegate: SysTrayItem {
                    required property var modelData
                    item: modelData
                    hostWindow: root.hostWindow
                }
            }
            Repeater {
                model: ScriptModel { values: root.hasOverflow ? root.backgroundApps : [] }
                delegate: BackgroundAppIcon {
                    required property var modelData
                    app: modelData
                    hostWindow: root.hostWindow
                }
            }
        }
    }

    Item {
        id: chevronBtn
        objectName:"system-tray-chevron"
        visible: root.hasOverflow
        width: 16
        height: 16
        Layout.alignment: Qt.AlignVCenter

        CFVI {
            anchors.centerIn: parent
            icon: "chevron-left.svg"
            color:TopBarStyle.colorFor(root.hostWindow?.screen || QsWindow.window?.screen,"right")
            size: 14
            objectName:"system-tray-direction"
            rotation: root.expanded ? 180 : 0


        }

        MouseArea {
            anchors.fill: parent
            anchors.margins: -4
            cursorShape: Qt.PointingHandCursor
            onClicked: root.expanded = !root.expanded
        }
    }
}
