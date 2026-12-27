"""Offscreen checks of the two installer dependency summaries without real actions."""
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import test_qml_interface as qml

SOURCE = Path(os.getenv("QUICKINTOSH_TEST_SOURCE", Path(__file__).resolve().parents[1] / "shell/src"))

SCENE = """import QtQuick
import Quickshell
import qs.services
import qs.ui.installer.widgets

Scope {
    id: test
    Item {
        width: 720
        height: 160
        PlanStatus { id: summary; overview: true; width: 720 }
        PlanStatus { id: details; overview: false; width: 720; y: 80 }
    }

    function buttons(item) {
        if (item instanceof IButton) return item.visible ? [item] : []
        const result = []
        for (const child of item.children) result.push(...buttons(child))
        return result
    }

    function check(ok, label) {
        if (!ok) {
            console.error("PLAN_FAILURE", label)
            Qt.exit(2)
            throw new Error(label)
        }
    }

    function verify(message) {
        check(summary.subtitle === message, "overview " + summary.subtitle)
        check(details.subtitle === message, "details " + details.subtitle)
        for (const row of [summary, details]) {
            const actions = buttons(row)
            const link = row === summary && InstallerState.missing > 0
            check(actions.length === (link ? 2 : 1), "button count")
            if (link) check(actions[0].text === "Installer…" && actions[0].enabled, "install link")
            const retry = actions[actions.length - 1]
            check(retry.text === "Revérifier" && retry.enabled === !InstallerState.planBusy, "retry")
        }
    }

    Timer {
        interval: 10
        running: true
        onTriggered: {
            const state = InstallerState
            test.check(summary.title === "Dépendances" && details.title === "État", "titles")
            const error = "Impossible de lire la liste des dépendances"
            test.verify(error)
            state.planError = "code 9"
            test.verify(error + " : code 9")
            state.planBusy = true
            test.verify("Vérification de ce qui est installé…")
            state.planBusy = false
            state.planError = ""
            state.plan = {supported: false}
            const ready = "Tout ce dont Quickintosh a besoin est installé"
            test.verify("Distribution non gérée : installe les paquets avec ton gestionnaire de paquets")
            state.plan = {supported: true}
            test.verify(ready)
            test.buttons(summary)[0].clicked()
            test.check(state.retries === 1, "overview retry")
            test.buttons(details)[0].clicked()
            test.check(state.retries === 2, "details retry")
            state.missing = 3
            test.verify("3 paquet(s) manquant(s)")
            test.buttons(summary)[0].clicked()
            test.check(!state.pages.length, "navigation must be deferred")
            Qt.callLater(test.finish)
        }
    }

    function finish() {
        check(InstallerState.pages.join(",") === "DependenciesPage", "navigation destination")
        check(InstallerState.retries === 2, "unexpected plan refresh")
        InstallerState.missing = 0
        verify("Tout ce dont Quickintosh a besoin est installé")
        console.log("PLAN_STATUS_OK")
        Qt.quit()
    }
}
"""


@unittest.skipUnless(qml.QS, "requires Quickshell")
class PlanStatusTest(unittest.TestCase):
    def test_overview_and_details(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            widgets = Path("ui/installer/widgets")
            (root / widgets).mkdir(parents=True)
            for name in ("PlanStatus", "IRow", "IButton"):
                file = widgets / (name + ".qml")
                (root / file).write_bytes((SOURCE / file).read_bytes())
            (root / widgets / "qmldir").write_text("PlanStatus PlanStatus.qml\nIRow IRow.qml\nIButton IButton.qml\n")

            components = root / "components"
            components.mkdir()
            (components / "qmldir").write_text("CFText CFText.qml\nCFVI CFVI.qml\n")
            (components / "CFText.qml").write_text("import QtQuick\nText { property bool gray: false }")
            (components / "CFVI.qml").write_text(
                "import QtQuick\nItem { property string icon; property int size; property bool colorized }"
            )
            services = root / "services"
            services.mkdir()
            stubs = {
                "I18n": "function tr(s) { return s }",
                "ShellMotion": "function duration(ms) { return 0 }",
                "Theme": 'property color textPrimary: "black"; property color accent: "blue"; readonly property color onAccent: Qt.rgba(1,1,1,1)',
                "InstallerState": """
                    property bool planBusy: false
                    property string planError: ""
                    property var plan: null
                    property int missing: 0
                    property int retries: 0
                    property var pages: []
                    function runPlan() { retries++ }
                    function requestPage(page) { pages = pages.concat(page) }
                """,
            }
            (services / "qmldir").write_text("".join(f"singleton {name} {name}.qml\n" for name in stubs))
            for name, body in stubs.items():
                (services / (name + ".qml")).write_text("pragma Singleton\nimport QtQuick\nQtObject { " + body + " }")
            with patch.dict(os.environ, HOME=directory, DBUS_SESSION_BUS_ADDRESS="unix:path=/nonexistent",
                            DBUS_SYSTEM_BUS_ADDRESS="unix:path=/nonexistent"):
                output = qml.Interface.run_qml(self, directory, SCENE)
            self.assertIn("PLAN_STATUS_OK", output)
            self.assertNotRegex(output, "PLAN_FAILURE|TypeError|ReferenceError|Binding loop|Unable to assign")
