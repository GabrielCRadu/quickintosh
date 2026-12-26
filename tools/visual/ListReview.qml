pragma ComponentBehavior: Bound
import QtQuick
import QtTest
import Quickshell
import Quickshell.Wayland
import ReviewClock 1.0
import qs.services
import qs.ui.widgets.types as Widgets

ShellRoot {
    id: review
    readonly property string theme: Quickshell.env("REVIEW_THEME")
    readonly property bool light: theme === "light"
    readonly property var palette: ({
        primary: light ? "#141414" : "#ffffff", secondary: light ? "#525252" : "#cccccc",
        tertiary: light ? "#888888" : "#aaaaaa", divider: "#30808080", surface: "#30808080"
    })
    readonly property var phases: ["hover", "note", "save", "task", "cancel", "row"]
    readonly property var intervals: [55, 80, 80, 80, 80, 35]
    property int phase: -1
    property int frame: 0
    property real pulse: 0
    NumberAnimation on pulse { from: 0; to: 1; duration: 5000; loops: Animation.Infinite }
    PanelWindow {
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        implicitWidth: 704
        implicitHeight: 696
        anchors { top: true; left: true }
        Rectangle {
            id: scene
            TestCase { id: pointer; when: false; name: "ListPointer" }
            anchors.fill: parent
            color: review.light ? "#eeeff3" : "#242528"
            Repeater {
                id: groups
                model: ["s", "m", "l"]
                Item {
                    id: row
                    required property int index
                    required property string modelData
                    property alias notes: notes
                    property alias tasks: tasks
                    y: [8, 178, 348][index]
                    width: index === 0 ? 158 : 338
                    height: index === 2 ? 338 : 158
                    Widgets.NotesWidget { id: notes; x: 8; width: row.width; height: row.height; size: row.modelData; look: review.palette }
                    Widgets.TasksWidget { id: tasks; x: 360; width: row.width; height: row.height; size: row.modelData; look: review.palette }
                }
            }
        }
    }
    function next() {
        frame = 0
        const medium = groups.itemAt(1)
        switch (phases[++phase]) {
        case "hover":
            if (NotesState.notes.length !== 4 || TasksState.pending.length !== 2) return Qt.exit(4)
            pointer.mouseMove(medium.notes, 90, 12)
            break
        case "note":
            pointer.mouseClick(medium.notes, 328, 11)
            if (!medium.notes.adding) return Qt.exit(5)
            break
        case "save":
            pointer.keyClick("a")
            pointer.keyClick(Qt.Key_Return, Qt.ShiftModifier)
            pointer.keyClick("b")
            pointer.keyClick(Qt.Key_Return)
            if (medium.notes.adding || NotesState.notes[0].text !== "a\nb") return Qt.exit(6)
            pointer.mouseMove(medium.tasks, 90, 12)
            break
        case "task":
            medium.tasks.openEditor()
            break
        case "cancel":
            pointer.keyClick("c")
            pointer.keyClick(Qt.Key_Return)
            if (!medium.tasks.adding || TasksState.pending.length !== 3) return Qt.exit(7)
            pointer.keyClick("d")
            pointer.keyClick(Qt.Key_Escape)
            if (medium.tasks.adding || TasksState.pending.length !== 3) return Qt.exit(8)
            break
        case "row":
            pointer.mouseMove(medium.tasks, 80, 43)
            break
        default:
            pointer.mouseClick(medium.tasks, 8, 43)
            Qt.exit(TasksState.pending.length === 2 && !WidgetState.typing ? 0 : 9)
            return
        }
        driver.step(0)
    }
    ReviewTime {
        id: driver
        onReady: {
            if (review.phase < 0) { review.next(); return }
            const file = review.theme + "-" + review.phases[review.phase] + "-" + review.frame * 25 + ".png"
            if (!scene.grabToImage(result => {
                if (!result.saveToFile(Quickshell.env("REVIEW_PATH") + "/" + file)) { Qt.exit(2); return }
                if (++review.frame < 5) driver.step(review.intervals[review.phase])
                else Qt.callLater(review.next)
            })) Qt.exit(3)
        }
    }
    Component.onCompleted: {
        // Keep the caret visible while the capture clock steps independently of wall time.
        driver.freezeCaret()
        driver.step(750)
    }
}
