"""Switch clock faces and agenda modes with a real local SystemClock."""
import os
from pathlib import Path
import tempfile
import unittest

import test_qml_interface as qml

SOURCE = Path(os.getenv("QUICKINTOSH_TEST_SOURCE", Path(__file__).resolve().parents[1] / "shell/src"))


@unittest.skipUnless(qml.QS, "requires Quickshell")
class DateWidgets(unittest.TestCase):
    def test_faces_and_month(self):
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory)
            (app / "ui").symlink_to(SOURCE / "ui", target_is_directory=True)
            services = app / "services"
            services.mkdir()
            for name, body in {
                "ShellMotion": "function duration(value) { return value }",
                "SettingsPreferences": "property var accessibility: ({reduceMotion: false})",
                "I18n": 'property string lang: "pt_BR"; function tr(text) { return text }',
                "Theme": 'property color accent: "blue"; property color textPrimary: "white"',
                "CalendarState": "property bool available: true; property var events: []",
            }.items():
                (services / (name + ".qml")).write_text("pragma Singleton\nimport QtQuick\nQtObject {" + body + "}")
            (services / "qmldir").write_text("".join(
                f"singleton {path.stem} {path.name}\n" for path in services.glob("*.qml")))
            output = qml.Interface.run_qml(self, directory, '''import QtQuick
import Quickshell
import qs.services
import qs.ui.widgets.types as Widgets
Scope {
    Widgets.ClockWidget {
        id: face
        width: 158; height: 158
        look: ({light: false, primary: "white"})
    }
    Widgets.CalendarWidget { id: month; size: "m"; width: 338; height: 158 }
    Timer {
        interval: 100
        running: true
        repeat: true
        property int step: 0
        function labels(item) {
            let result = item.text === undefined ? [] : [item.text]
            for (const child of item.children) result = result.concat(labels(child))
            return result
        }
        function check(ok) {
            if (!ok) { console.log("failed step", step); Qt.exit(5) }
        }
        onTriggered: {
            const current = new Date()
            const active = face.children[0].item
            const visible = labels(month)
            switch (++step) {
            case 1:
                check(active.children.length >= 60 && labels(active)[0].includes(":"))
                check(month.days === new Date(current.getFullYear(), current.getMonth()+1, 0).getDate())
                check(month.lead === (new Date(month.year, month.month, 1).getDay()+7-month.start)%7)
                check(visible.includes("28"))
                face.variant = "digital"
                month.widgetData = {calendarFirstDay: 1}
                CalendarState.events = [1,2,3,4].map(i => ({title:"QA"+i, time:"10:00"}))
                break
            case 2:
                check(active.size === "s" && active.look.primary === "white")
                check(month.start === 1 && visible.filter(s => /^[0-9]+$/.test(s)).length === 1)
                check(visible.includes("QA3") && !visible.includes("QA4"))
                month.widgetData = {calendarEvents: false}
                face.size = "m"
                break
            case 3:
                check(active.size === "m" && visible.includes("28") && !visible.includes("QA1"))
                face.variant = "indices"
                break
            case 4:
                check(active.indices && active.localClock)
                face.variant = "quarter"
                break
            case 5:
                check(active.quarter && !active.indices)
                face.variant = "numbered"
                break
            case 6:
                check(active.face === "numbered")
                face.variant = ""
                break
            case 7:
                check(active.children.length >= 60)
                console.log("DATES_OK")
                Qt.quit()
            }
        }
    }
}''')
            self.assertIn("DATES_OK", output)
            self.assertNotRegex(output, "TypeError|ReferenceError|Binding loop|failed step|Unable to assign")

    def test_expanded_calendar(self):
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory)
            original = SOURCE / "ui/topbar/notch/dashboard/CalendarExpanded.qml"
            (app / original.name).write_text(original.read_text().replace(
                "today: new Date()", "today: new Date(2024, 1, 29)"))
            (app / "CtrlButton.qml").write_text(
                "import QtQuick\nItem { property string icon; property int size; signal clicked() }")
            services = app / "services"
            services.mkdir()
            for name, body in {
                "I18n": 'property string lang: "pt_BR"; function tr(text) { return text }',
                "Theme": 'property color accent: "blue"',
                "CalendarState": "property bool available: true; property var events: []",
            }.items():
                (services / (name + ".qml")).write_text("pragma Singleton\nimport QtQuick\nQtObject {" + body + "}")
            (services / "qmldir").write_text("".join(
                f"singleton {path.stem} {path.name}\n" for path in services.glob("*.qml")))
            output = qml.Interface.run_qml(self, directory, '''import QtQuick
import Quickshell
Scope {
    CalendarExpanded { id: month; width: 800; height: 220 }
    function leaves(item, result) {
        if (item instanceof Text && /^[0-9]{1,2}$/.test(item.text)) result.push(item)
        for (const child of item.children) leaves(child, result)
    }
    function verify(offset) {
        month.monthOffset = offset
        const start = new Date(2024, 1 + offset, 1)
        const end = new Date(2024, 2 + offset, 0)
        const cursor = new Date(start)
        while (cursor.getDay() !== 1) cursor.setDate(cursor.getDate() - 1)
        const labels = []
        leaves(month, labels)
        if (labels.length !== 7 * month.rows) return false
        for (const label of labels) {
            if (+label.text !== cursor.getDate() ||
                label.font.bold !== (cursor.getTime() === month.today.getTime())) return false
            cursor.setDate(cursor.getDate() + 1)
        }
        cursor.setDate(cursor.getDate() - 1)
        const limit = new Date(end)
        limit.setDate(limit.getDate() + 7)
        return cursor.getDay() === 0 && cursor >= end && cursor < limit
    }
    Timer {
        running: true
        interval: 80
        onTriggered: {
            for (let offset = -48; offset <= 48; ++offset) {
                if (!verify(offset)) { console.error("Incorrect month", offset); Qt.exit(2); return }
            }
            for (let batch = 0; batch < 7; ++batch) {
                const start = Date.now()
                for (let k = -18; k < 18; ++k) month.monthOffset = k
                console.log("MONTHS", Date.now() - start)
            }
            Qt.quit()
        }
    }
}''')
            timings = [int(line.split()[-1]) for line in output.splitlines() if "MONTHS " in line]
            self.assertEqual(len(timings), 7, output[-500:])
            self.assertNotRegex(output, "TypeError|ReferenceError|Binding loop|Unable to assign")
            print("Calendar navigation (ms)", timings[1:])
