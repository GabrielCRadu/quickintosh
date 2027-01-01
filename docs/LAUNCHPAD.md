# Full-screen Launchpad

Launchpad normally opens in Spotlight, by category. **Settings → Desktop & Dock →
Launchpad → Launchpad style → Full screen** chooses the one of macOS up to Sequoia
instead: pages of applications over the blurred wallpaper. Every way to Launchpad
(Dock, Alt+P, hot corner, Apple menu, controller) then opens it, and closes it again.

| Input | Result |
|---|---|
| Type | Searches names, also by initials ("gb" finds GarageBand) |
| Arrow keys, Return | Selects and opens |
| Ctrl or Super with Left and Right, Page Up and Page Down | Turns the page |
| Two fingers sideways, mouse wheel, pulling the empty space, the dots | Turns the page |
| Drag an icon | Changes the order; at the edge of the screen it goes to another page |
| Drag an application onto another | Makes a folder; click its name to change it |
| Hold an icon, or hold Alt | The icons wobble; what you installed yourself can be deleted |
| Escape, or a click on the empty space | Goes back one step, then closes |

## Design

- `services/LaunchpadState.qml`: whether it is open and on which screen, and the saved order.
  `LauncherState.openApplications()` is the one place that chooses between the two styles.
- `launchpad/LaunchpadModel.js`: sizes, pages, folders and search, without QML.
- `launchpad/LaunchpadPage.qml`: what is drawn, and the keyboard, pointer and controller.
- The window exists only while it is open. The order is in
  `~/.config/quickintosh/core/launchpad.json`, read when it first opens and written when it changes.
- An application that is removed leaves its place reserved until the order is next changed by hand.
  New ones go after the last one and have a blue dot until they are opened from here.
- The Dock moves above this window as it does for the overview, and leaves while a folder is open.

The proportions come from captures of macOS El Capitan to Sequoia on screens from 1280×720 to
2560×1440; `tests/test_launchpad_model.cjs` holds the measurements.
`tests/test_launchpad_ui.py` uses the real window and Dock on a private compositor.
