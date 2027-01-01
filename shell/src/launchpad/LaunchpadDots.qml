import QtQuick
import qs.services

Row {
    id: dots
    required property LaunchpadPager pager
    spacing: 0
    visible: pager.count > 1
    Repeater {
        model: dots.pager.count
        Item {
            id: dot
            required property int index
            objectName: "launchpad-dot-" + index
            width: 20
            height: 20
            Accessible.role: Accessible.PageTab
            Accessible.name: I18n.tr("Page %1").arg(index + 1)
            Accessible.onPressAction: dots.pager.go(index)
            Rectangle {
                anchors.centerIn: parent
                width: 8
                height: 8
                radius: 4
                color: "white"
                opacity: dot.index === dots.pager.page ? 1 : .3
            }
            MouseArea { anchors.fill: parent; onClicked: dots.pager.go(dot.index) }
        }
    }
}
