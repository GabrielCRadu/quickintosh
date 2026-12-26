"""Measure synchronous Wi-Fi list changes in two packaged shells on private Wayland."""
import argparse
import os
from pathlib import Path
import re
import statistics
import sys
import tempfile

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "tests"))
from private_screen import PrivateScreen

SCENE = """import QtQuick
import Quickshell
import qs.services
import qs.ui.settings.pages as SettingsViews
import qs.ui.topbar.statusarea.controlcenter.panels as PanelViews
Scope {
    Item {
        width: 1080
        height: 720
        PanelViews.CCWifiPanel { width: 360; opened: true }
        SettingsViews.WifiPage { width: 600; height: 720 }
    }
    Timer {
        property int step: 0
        interval: 90
        running: true
        repeat: true
        onTriggered: {
            const start = Date.now()
            for (let i = 0; i < 10; ++i) {
                NetworkManager.preview = "Casa_5G"
                NetworkManager.preview = "Visitantes"
                NetworkManager.preview = "idle"
                NetworkManager.preview = "off"
            }
            console.log("CYCLE", step, Date.now()-start)
            if (++step === 7) { stop(); Qt.quit() }
        }
    }
    Component.onCompleted: NetworkManager.preview = "off"
}"""


DIALOGS = """import QtQuick
import Quickshell
import qs.services
import qs.ui.settings.pages as SettingsViews
Scope {
    SettingsViews.WifiPage { id: page; width: 600; height: 720 }
    Timer {
        property int step: 0
        interval: 90
        running: true
        repeat: true
        onTriggered: {
            NetworkManager.preview = "Casa_5G"
            const start = Date.now()
            for (let i = 0; i < 10; ++i) {
                page.openManualJoin()
                page.submitManualJoin("")
                if (!page._manualError) return Qt.exit(4)
                page.closeManualJoin()
                NetworkManager.detailsSSID = "Casa_5G"
                page.openDetails("Casa_5G")
                if (!page._detailsOpen) return Qt.exit(5)
                page.closeDetails()
                if (NetworkManager.detailsSSID) return Qt.exit(6)
            }
            console.log("CYCLE", step, Date.now()-start)
            if (++step === 7) { stop(); Qt.quit() }
        }
    }
}
"""


def measure(bundle, scene):
    extra = {}
    if os.getenv("QUICKINTOSH_TEST_DRM"):
        extra.update(WLR_RENDERER="gles2", WLR_RENDER_DRM_DEVICE=os.environ["QUICKINTOSH_TEST_DRM"],
                     LIBGL_ALWAYS_SOFTWARE="0")
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp) / "app"
        root.mkdir()
        for item in (bundle.resolve() / "shell").iterdir():
            if item.name != "shell.qml":
                (root / item.name).symlink_to(item)
        (root / "shell.qml").write_text(scene)
        with PrivateScreen(tmp, extra=extra) as screen:
            code = screen.shell(root).wait(timeout=50)
        log = (Path(tmp) / "qs.log").read_text()
        samples = re.findall(r"CYCLE (\d+) (\d+)", log)
        if (code or [int(i) for i, _ in samples] != list(range(7))
                or re.search("TypeError|ReferenceError|Binding loop|Unable to assign", log)):
            raise RuntimeError(log[-2000:])
        return [int(ms) for _, ms in samples[1:]]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("before", type=Path)
    parser.add_argument("after", type=Path)
    parser.add_argument("--dialogs", action="store_true", help="Open and close each Wi-Fi dialog ten times")
    args = parser.parse_args()
    results = {"before": [], "after": []}
    for version in ("before", "after", "after", "before"):
        samples = measure(getattr(args, version), DIALOGS if args.dialogs else SCENE)
        results[version].extend(samples)
        print(version, samples, flush=True)
    for version, samples in results.items():
        print(version, statistics.median(samples), "ms per 20 dialogs" if args.dialogs else "ms per 40 changes")


if __name__ == "__main__":
    main()
