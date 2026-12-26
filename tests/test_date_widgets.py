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
