"""Check the packaged theme without connecting to a desktop or applying settings."""
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

from private_screen import PrivateScreen, QS, SWAY

SOURCE = os.environ.get("QUICKINTOSH_TEST_SOURCE")
REFERENCE = "616b51847a7be393b54c75c885061ecd33ee2b4889b9a460978588e4eb287607"

SCENE = """import QtQuick
import Quickshell
import qs.services
Scope {
    id: review
    property var theme: Theme
    function capture() {
        const state = ShellConfig.options.appearance
        if (Theme.applyToCompositor) return Qt.exit(4)
        for (const lang of ["en", "pt_BR", "es"]) {
            ShellConfig.options.general.language = lang
            console.log("DATA", JSON.stringify([lang, Theme.blurGeneral, Theme.variantTable,
                        Theme.blurPresets, Theme.glassElements, Theme.elementSpecs]))
        }
        for (const mode of ["light", "dark", "glass", "blur:aurora", "invalid"]) {
            Theme.setMode(mode)
            Theme.setBlurPreset("")
            const colors = {}
            for (const key of Object.keys(Theme.current).sort()) {
                const c = Theme[key]
                colors[key] = [c.r, c.g, c.b, c.a]
            }
            console.log("DATA", JSON.stringify([mode, Theme.mode, Theme.iconTheme, Theme.blurPreset,
                        colors, Theme.elementSpecs.map(item => Theme.glassDefault(item.key))]))
        }
        Theme.setMode("light")
        for (const preset of ["kawase", "haze", "frost", "prism", "aurora", "invalid"]) {
            Theme.setBlurPreset(preset)
            console.log("DATA", JSON.stringify([preset, Theme.effective(), Theme.blurPayload()]))
            Theme.setBlurParam("size", 16)
            Theme.setBlurParam("glass.size", 17)
            Theme.setBlurParam("popups", true)
            Theme.setBlurParam("unknown", 55)
            state.blurLayers = false
            console.log("DATA", JSON.stringify([Theme.blurValue("size"), Theme.blurPayload()]))
            state.blurLayers = true
        }
        Theme.setBlurPreset("aurora")
        Theme.setGlassParam("*", "tintAlpha", .18)
        Theme.setGlassParam("menus", "tintAlpha", .37)
        Theme.setGlassParam("notifcenter", "blurRadius", 3)
        function snapshot() {
            return ["*", "menus", "widget-editor", "notifpopup", "dock"].map(name =>
                [name, Theme.glassValue(name, "tintAlpha"), Theme.glassValue(name, "blurRadius"),
                 Theme.glassOverridden(name, "tintAlpha")])
        }
        console.log("DATA", JSON.stringify(snapshot()))
        Theme.receiveGlass(JSON.stringify(["*", "tintAlpha", .6]))
        Theme.receiveGlass(JSON.stringify(["dock", "blurRadius", 100]))
        console.log("DATA", JSON.stringify(snapshot()))
        Theme.previewGlass = null
        Theme.setGlassParam("*", "tintAlpha", .2)
        Theme.resetGlassElement("notifcenter")
        console.log("DATA", JSON.stringify(snapshot()))
        for (let batch = 0; batch < 7; ++batch) {
            let sum = 0
            const start = Date.now()
            for (let i = 0; i < 2000; ++i)
                sum += Theme.blurValue("size") + Theme.glassValue("cc", "refractionWidth")
            console.log("READS", batch, Date.now() - start, sum)
        }
        Qt.quit()
    }
    Timer {
        interval: 150
        running: true
        repeat: true
        onTriggered: if (ShellConfig.ready && I18n.ready) { stop(); review.capture() }
    }
}
"""


@unittest.skipUnless(SOURCE and QS and SWAY, "requires a built shell and Sway")
class ThemeService(unittest.TestCase):
    def test_palette_profiles_and_compositor_payload(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory) / "app"
            root.mkdir()
            for item in Path(SOURCE).iterdir():
                if item.name != "shell.qml":
                    (root / item.name).symlink_to(item)
            (root / "shell.qml").write_text(SCENE)
            extra = {}
            if os.getenv("QUICKINTOSH_TEST_DRM"):
                extra.update(WLR_RENDERER="gles2", WLR_RENDER_DRM_DEVICE=os.environ["QUICKINTOSH_TEST_DRM"],
                             LIBGL_ALWAYS_SOFTWARE="0")
            with PrivateScreen(directory, extra=extra) as screen:
                code = screen.shell(root).wait(timeout=25)
            output = (Path(directory) / "qs.log").read_text()
            self.assertEqual(code, 0, output[-1400:])
            self.assertNotRegex(output, "TypeError|ReferenceError|Binding loop|Unable to assign")
            records = [json.loads(line) for line in re.findall(r"qml: DATA (.*)", output)]
            self.assertEqual(len(records), 23, output[-1000:])
            self.assertEqual([r[0] for r in records[:3]], ["en", "pt_BR", "es"])
            self.assertEqual(records[6][3], "aurora")
            self.assertTrue(all("hl.config" in records[i][2] for i in range(8, 18, 2)))
            self.assertEqual(records[21][-1][2], 8)
            reads = re.findall(r"READS [1-6] (\d+) 52000", output)
            self.assertEqual(len(reads), 6)
            print("Theme reads (ms)", reads)
            data = json.dumps(records, sort_keys=True, ensure_ascii=False).encode()
            if os.getenv("QI_THEME_REPORT"):
                Path(os.environ["QI_THEME_REPORT"]).write_bytes(data)
            self.assertEqual(hashlib.sha256(data).hexdigest(), REFERENCE)


    def test_compositor_switch_and_errors(self):
        with tempfile.TemporaryDirectory() as directory:
            home = Path(directory)
            root = home / "app"
            root.mkdir()
            for item in Path(SOURCE).iterdir():
                if item.name not in ("shell.qml", "services"):
                    (root / item.name).symlink_to(item)
            services = root / "services"
            services.mkdir()
            for item in (Path(SOURCE) / "services").iterdir():
                if item.name != "apply-appearance.sh":
                    (services / item.name).symlink_to(item)
            (services / "apply-appearance.sh").write_text('echo "$1" >> "$HOME/modes"\n')
            fake = home / "hyprctl"
            fake.write_text("""#!/bin/sh
if [ "$1" = monitors ]; then echo "[]"; exit 0; fi
echo "$1" >> "$HOME/commands"
case "$1" in
    eval) echo "$2" > "$HOME/rules"; echo ok ;;
    reload) echo 'fixture error' >&2; exit 1 ;;
esac
""")
            fake.chmod(0o700)
            (root / "shell.qml").write_text("""import QtQuick
import Quickshell
import qs.services
Scope {
    property var theme: Theme
    Timer {
        interval: 150
        running: true
        repeat: true
        property int phase: 0
        onTriggered: {
            if (!ShellConfig.ready) return
            const state = ShellConfig.options.appearance
            switch (phase) {
            case 0:
                Theme.setMode("blur:haze")
                Theme.applyToCompositor = true
                Theme.migrate()
                if (state.mode !== "glass" || state.blurPreset !== "haze") return Qt.exit(10)
                Theme.setBlurParam("size", "invalid")
                Theme.setBlurParam("passes", 4)
                ++phase
                break
            case 1:
                if (!state.blurApplied || state.blurStatus !== "ok") return
                ++phase
                Theme.setBlurPreset("")
                break
            case 2:
                if (state.blurApplied || theme.lastError !== "fixture error") return
                ++phase
                Theme.applyToCompositor = false
                Theme.setBlurPreset("prism")
                break
            case 3: ++phase; break
            default: Qt.quit()
            }
        }
    }
}
""")
            extra = {"PATH": str(home) + ":" + os.environ["PATH"]}
            if os.getenv("QUICKINTOSH_TEST_DRM"):
                extra.update(WLR_RENDERER="gles2", WLR_RENDER_DRM_DEVICE=os.environ["QUICKINTOSH_TEST_DRM"],
                             LIBGL_ALWAYS_SOFTWARE="0")
            with PrivateScreen(home, extra=extra) as screen:
                code = screen.shell(root).wait(timeout=15)
            self.assertEqual(code, 0, (home / "qs.log").read_text()[-1200:])
            self.assertEqual((home / "commands").read_text().splitlines(), ["eval", "reload"])
            rules = (home / "rules").read_text()
            self.assertNotIn("@TS@", rules)
            self.assertIn("size = 8, passes = 4", rules)
            self.assertIn('variant = "haze"', rules)


class DesktopAppearance(unittest.TestCase):
    def test_isolated_desktop_settings(self):
        source = Path(SOURCE) if SOURCE else Path(__file__).resolve().parents[1] / "shell/src"
        with tempfile.TemporaryDirectory() as folder:
            home = Path(folder)
            script = home / "services/apply-appearance.sh"
            script.parent.mkdir()
            shutil.copyfile(source / "services" / script.name, script)
            (home / "tools").mkdir()
            (home / "tools/quickintosh-colors").write_text('echo "$1" >> "$HOME/colors"\n')
            commands = home / "bin"
            commands.mkdir()
            for tool in ("dirname", "sed", "sh"):
                (commands / tool).symlink_to(shutil.which(tool))
            config = home / "user config"
            data = home / "user data"
            env = dict(HOME=folder, PATH=str(commands), XDG_CONFIG_HOME=str(config), XDG_DATA_HOME=str(data))
            files = {}
            for path, key in [("gtk-3.0/settings.ini", "gtk-icon-theme-name"),
                              ("gtk-4.0/settings.ini", "gtk-icon-theme-name"),
                              ("qt5ct/qt5ct.conf", "icon_theme"), ("qt6ct/qt6ct.conf", "icon_theme"),
                              ("kdeglobals", "Theme")]:
                target = config / path
                target.parent.mkdir(parents=True, exist_ok=True)
                files[target] = f"[Icons]\n{key}=OLD\n[Other]\nTheme=unchanged\n"
                target.write_text(files[target])
            for tool, mode in (("dconf", "dark"), ("gsettings", "light")):
                fake = commands / tool
                fake.write_text('#!/bin/sh\necho "$@" >> "$HOME/calls"\n')
                fake.chmod(0o700)
                icons = "MacTahoe-" + mode
                (data / "icons" / icons).mkdir(parents=True)
                subprocess.run(["sh", script, mode], env=env, check=True)
                for path, original in files.items():
                    self.assertEqual(path.read_text(), original.replace("OLD", icons))
                calls = (home / "calls").read_text().splitlines()
                self.assertEqual(len(calls), 2)
                self.assertIn("prefer-" + mode, calls[0])
                self.assertIn(icons, calls[1])
                fake.unlink()
                (home / "calls").unlink()
            self.assertEqual(subprocess.run(["sh", script, "invalid"], env=env).returncode, 2)
            self.assertEqual((home / "colors").read_text().splitlines(), ["dark", "light"])
