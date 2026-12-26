"""Installer UI protocol with local fake programs and no system changes."""
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch

import test_qml_interface as qml

SOURCE = Path(os.getenv("QUICKINTOSH_TEST_SOURCE", Path(__file__).resolve().parents[1] / "shell/src"))


@unittest.skipUnless(qml.QS, "requires Quickshell")
class InstallerState(unittest.TestCase):
    def test_plan_commands_and_results(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            services = root / "services"
            services.mkdir()
            for file in ("InstallReport.js", "InstallerState.qml"):
                (services / file).write_bytes((SOURCE / "services" / file).read_bytes())
            (services / "qmldir").write_text("singleton InstallerState InstallerState.qml\nsingleton I18n I18n.qml\n")
            (services / "I18n.qml").write_text("pragma Singleton\nimport QtQuick\nQtObject {function tr(s){return s}}")
            (root / "tools").symlink_to(SOURCE / "tools", target_is_directory=True)
            commands = root / "bin"
            commands.mkdir()
            (commands / "sh").symlink_to("/bin/sh")
            for name, body in {
                "pgrep": "exit 0",
                "git": 'echo "$@" >>"$HOME/git-args"',
                "fish": r'''test "$1" = "$QUICKINTOSH_SETUP" || exit 55
shift
echo "$@" >>"$HOME/args"
case "$1" in
 --deps-plan)
  echo 'checking'
  echo '{"supported":true,"have":["extra","quickshell"],"skipped":["grim|manual"],"repo":["jq","another"]}'
  ;;
 --doctor) printf '\033[32m[ok] check\033[0m\n'; echo '[!!] missing:' >&2 ;;
 --uninstall) exit 7 ;;
 --cli) if [ "$3" = "--deps-only" ]; then
          test "$QUICKINTOSH_ROOT_CMD" = pkexec || exit 8
          echo '[exit 0]'
          exit 126
        fi
        echo '==> install' ;;
esac''',
            }.items():
                command = commands / name
                command.write_text("#!/bin/sh\n" + body + "\n")
                command.chmod(0o755)
            with patch.dict(os.environ, HOME=directory, PATH=str(commands),
                            QUICKINTOSH_SETUP=directory + "/repo's folder/setup.fish",
                            XDG_DATA_HOME=directory + "/data", XDG_STATE_HOME=directory + "/state"):
                output = qml.Interface.run_qml(self, directory, '''import QtQuick
import Quickshell
import qs.services
Scope {
    Timer {
        property int stage: 0
        property int attempts: 0
        interval: 40
        running: true
        repeat: true
        function check(value) {
            if (!value) { console.log("bad stage", stage); Qt.exit(6) }
        }
        onTriggered: {
            const state = InstallerState
            if (++attempts > 120) { Qt.exit(7); return }
            if (!stage && !state.plan && !state.planError) return
            if (state.planBusy || state.depsRunning || state.busy) return
            switch (++stage) {
            case 1:
                check(state.missing === 2 && state.otherPkgs.join(",") === "extra,another")
                check(state.stateOf("jq") === "install" && state.stateOf("grim") === "skipped")
                check(state.stateOf("quickshell") === "installed")
                state.doctor()
                state.uninstall()
                break
            case 2:
                check(state.logLines.length === 2 && state.logLines.some(l => l.kind === "warn"))
                check(state.logLines.some(l => l.kind === "ok" && l.text === "[ok] check"))
                state.installDeps()
                break
            case 3:
                check(state.depsResult === "cancelled" && state.depsLog.includes("[exit 0]"))
                state.optLaunch = false
                state.install()
                break
            case 4:
                check(state.notice === "Terminé." && state.logLines[0].kind === "step")
                state.update()
                break
            case 5:
                check(state.runKind === "update" && state.notice === "Terminé.")
                state.uninstall()
                break
            case 6:
                check(state.logLines[0].text.endsWith("7") && state.notice.includes("erreur"))
                state.plan = {supported: false}
                check(state.stateOf("jq") === "manual" && !state.missing)
                console.log("INSTALLER_OK")
                Qt.quit()
            }
        }
    }
}''')
            self.assertIn("INSTALLER_OK", output)
            self.assertNotRegex(output, "bad stage|TypeError|ReferenceError|Binding loop|Unable to assign")
            args = (root / "args").read_text().splitlines()
            self.assertEqual(args.count("--uninstall -y"), 1)
            self.assertEqual(args.count("--cli -y --skip-deps --no-launch"), 2)
            self.assertEqual((root / "git-args").read_text().strip(), f"-C {directory}/repo's folder pull --ff-only")
