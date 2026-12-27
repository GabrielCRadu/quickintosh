"""Drag real Settings rows, check persistence and menu selection in private Hyprland."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import time

QML = """
import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import qs.services
import qs.ui.settings.pages
import qs.ui.topbar.statusarea
ShellRoot {
    id: qa
    TestCase { id: driver; when: false }
    FloatingWindow {
        id: window
        visible: true
        implicitWidth: 560
        implicitHeight: 800
        color: Theme.isLight ? "white" : "#202020"
        StatusArea { id: bar; hostWindow: window; barWidth: window.width }
        TopBarPage { id: page; y: 36; width: parent.width; height: Math.min(760, parent.height-36) }
    }
    function item(name) { return driver.findChild(page, "panel-" + name) }
    IpcHandler {
        target: "layoutQA"
        function state(): string {
            const row = qa.item("row-display")
            const button = driver.findChild(bar, "menubar-target-volumeOpened")
            const pill = button.children.find(c => c.active === true)
            return JSON.stringify({ready: ShellConfig.ready && !!row && row.width > 0,
                icons: bar.itemOrder.map(id => {
                    const icon = qa.item("icon-" + id)
                    return icon && icon.status === Image.Ready && icon.width === 20 && icon.height === 20
                        && icon.parent.parent === qa.item("row-" + id)
                }),
                order: bar.itemOrder, enabled: ShellConfig.options.topbar.brightnessVisible,
                scroll: page.contentItem.contentY, width: button.width, highlight: pill?.width,
                separators: row?.children.filter(c => c.height === 1).length})
        }
        function click(name: string): void {
            const control = qa.item(name)
            driver.mouseClick(control, control.width/2, control.height/2)
        }
        function drag(id: string, to: string): void {
            const row = qa.item("row-" + id)
            const start = row.mapToItem(page, 10, row.height/2)
            const end = to === "edge" ? page.height-5 : qa.item("row-" + to).mapToItem(page, 45, row.height/2).y
            driver.mousePress(page, start.x, start.y)
            driver.mouseMove(page, start.x, end, 25)
        }
        function cancel(): void {
            driver.keyClick(Qt.Key_Escape)
            driver.mouseRelease(page, 90, 460)
        }
        function release(to: string): void {
            const target = qa.item("row-" + to)
            const point = target.mapToItem(page, 45, target.height/2)
            driver.mouseRelease(page, point.x, Math.min(point.y, page.height-5))
        }
        function narrow(): void { page.height = 375 }
        function select(): void {
            ShellConfig.options.topbar.volumeVisible = true
            ShellConfig.options.topbar.soundActiveOnly = false
            driver.findChild(bar, "menubar-target-volumeOpened").implicitWidth = 78
            Panels.volumeOpened = true
        }
    }
}
"""


def main():
    assert Path(os.environ["XDG_RUNTIME_DIR"]).resolve().is_relative_to("/tmp")
    assert os.environ["HYPRLAND_INSTANCE_SIGNATURE"].startswith("quickintosh-test")
    source = Path(os.environ["QUICKINTOSH_TEST_SOURCE"])
    out = Path(os.environ["QUICKINTOSH_REVIEW_DIR"])
    with tempfile.TemporaryDirectory() as tmp, (out / "panel.log").open("w") as log:
        app = Path(tmp)
        for file in source.iterdir():
            if file.name != "shell.qml":
                (app / file.name).symlink_to(file)
        (app / "shell.qml").write_text(QML)
        cmd = [os.environ["QUICKINTOSH_TEST_QS"], "-p", app]

        def ipc(*args):
            return subprocess.check_output([*cmd, "ipc", "call", "layoutQA", *args],
                                           text=True, stderr=subprocess.DEVNULL, timeout=6).strip()

        def state():
            time.sleep(.18)
            return json.loads(ipc("state"))

        for restart in (False, True):
            proc = subprocess.Popen(cmd, stdout=log, stderr=log)
            try:
                for _ in range(60):
                    assert proc.poll() is None, "panel fixture exited"
                    try:
                        current = state()
                        if current["ready"] and all(current["icons"]):
                            break
                    except (ValueError, subprocess.CalledProcessError):
                        pass
                else:
                    raise AssertionError("panel did not load")
                if restart:
                    assert current["order"] == moved, current
                    ipc("click", "reset-layout")
                    assert state()["order"] == initial
                    ipc("narrow")
                    time.sleep(.2)
                    ipc("drag", "display", "edge")
                    time.sleep(1.4)
                    assert state()["scroll"] > 0
                    ipc("release", "clock")
                    assert state()["order"] == moved
                    continue
                initial = current["order"]
                moved = initial[1:] + initial[:1]
                assert current["separators"] == 0
                ipc("select")
                selected = state()
                assert selected["width"] == selected["highlight"] == 78, selected
                ipc("click", "toggle-display")
                assert state()["enabled"] != current["enabled"]
                ipc("click", "toggle-display")
                ipc("drag", "display", "clock")
                assert state()["order"] == initial
                ipc("release", "clock")
                assert state()["order"] == moved
                ipc("drag", "display", "volume")
                ipc("release", "volume")
                assert state()["order"] == initial
                ipc("click", "move-down-display")
                assert state()["order"][1] == "display"
                ipc("click", "move-up-display")
                assert state()["order"] == initial
                ipc("drag", "display", "ai")
                ipc("cancel")
                assert state()["order"] == initial
                ipc("drag", "display", "clock")
                ipc("release", "clock")
                assert state()["order"] == moved
                assert state()["enabled"] == current["enabled"]
                assert all(state()["icons"])
            finally:
                proc.terminate()
                proc.wait(timeout=10)
    print("PASS panel drag, controls, auto-scroll, reset, restart and selection width")


if __name__ == "__main__":
    main()
