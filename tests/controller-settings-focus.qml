// Run as a shell entry point beside ControllerPanel.qml in the private UI test tree.
import QtQuick
import QtTest
import Quickshell
import qs.services

ShellRoot {
    id: test
    readonly property var xbox: ({id:17,player:1,name:"Xbox Wireless Controller",family:"Xbox",
        mapped:true,axes:[0,1,2,3,4,5],buttons:[0,1,2,3],battery:70})
    Component.onCompleted: {
        if (Quickshell.env("WLR_BACKENDS") !== "headless" || Quickshell.env("QUICKINTOSH_ISOLATED") !== "1") {
            Qt.exit(2)
            return
        }
        Controllers.settingsClient=true
        Controllers.method="controller"
        Controllers.backendDevices=[xbox]
    }
    FloatingWindow {
        visible:true
        implicitWidth:540
        implicitHeight:760
        MouseArea {
            id:header
            width:80; height:40
            onClicked:panel.back()
        }
        ControllerPanel { id:panel; anchors.fill:parent; anchors.topMargin:header.height }
        TestCase { id:input; when:false }
    }
    Timer {
        property int step:0
        interval:350
        running:true
        repeat:true
        onTriggered: {
            const nav=panel.navigator
            function expect(ok, reason) {
                if(!ok){console.error(reason,panel.section,nav.current,nav.engaged,panel.navigationStarted,Controllers.method);Qt.exit(1)}
            }
            switch(step++) {
            case 0:
                expect(Controllers.pad && !nav.engaged && !nav.current, "Passive connection took focus")
                Controllers.rawMove(12)
                break
            case 1:
                expect(nav.engaged && nav.current?.controllerId===17, "First direction missed Configure")
                Controllers.backendDevices=[Object.assign({},test.xbox,{battery:52})]
                break
            case 2:
                expect(nav.current?.controllerId===17 && nav.engaged, "Battery update lost selection")
                input.mouseClick(nav.current,nav.current.width/2,nav.current.height/2,Qt.LeftButton)
                break
            case 3:
                expect(panel.section==="device" && !nav.current && !nav.engaged, "Mouse left a selection")
                Controllers.rawMove(12)
                break
            case 4:
                expect(!!nav.current && nav.engaged, "Navigation did not resume")
                input.mouseClick(header,20,20,Qt.LeftButton)
                break
            case 5:
                expect(panel.overview && !nav.current && !nav.engaged && !panel.navigationStarted, "Header Back restored a selection")
                Controllers.rawMove(12)
                break
            case 6:
                expect(nav.current?.controllerId===17 && nav.engaged, "Header click blocked explicit input")
                Controllers.backendDevices=[]
                break
            case 7:
                Controllers.backendDevices=[test.xbox]
                break
            case 8:
                expect(panel.overview && !nav.current && !nav.engaged, "Reconnection took focus")
                panel.forceActiveFocus()
                input.keyClick(Qt.Key_Down)
                break
            case 9:
                expect(nav.engaged && nav.current?.controllerId===17, "Keyboard navigation did not resume")
                console.log("PASS controller settings focus")
                Qt.exit(0)
            }
        }
    }
}
