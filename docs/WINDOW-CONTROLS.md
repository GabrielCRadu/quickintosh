# Capture controls and native window controls

The Control Center crop button uses the existing region capture workflow. The
monitor button captures the monitor beneath the pointer through CaptureState;
it no longer starts recording. Both wait for the Control Center layer to finish
its normal exit before capture preparation. Cursor, clipboard and file preferences
remain owned by the capture pipeline. The phone button opens KDE Connect and
reports missing or failed launch attempts in the selected shell language.

Settings, Calculator, the control gallery and the installer share WindowControls.
Inactive windows use the grey MacTahoe PNG. Hover reveals the group symbols,
including the green restore artwork when maximized. Its green button maximizes the compositor workarea, retaining reserved bars, then
restores the normal geometry. It never requests exclusive fullscreen. Existing
MacTahoe PNG assets supply traffic-light artwork; keyboard focus has its own ring.
The widget editor is a layer panel without native traffic lights, not a native
maximizable window. Auxiliary color/About dialogs retain their existing controls.

Hyprland's xdg maximized hint is not its actual maximize state, and it ignores
native xdg minimize requests. The shared controller therefore uses the existing
GlassTracker client inventory and exact native addresses for acknowledged state,
resize, focus and maximize actions. Window-owned native bindings remain intact.
Normal sizing is clamped to the monitor workarea and quantized in Qt logical
pixels to avoid rounding past display edges at high scaling.

Minimizing first registers an on-demand restoration record, then unmaps the
window while retaining its object and content. The Dock merges these records
with its existing inventory and restores the exact owning process through IPC.
Restoration retains workspace, normal geometry and maximized state, including
the normal geometry to restore after unmaximizing. Activity Monitor uses the
same registry with its own user-only Qt local socket. No additional daemon runs.
Records live in XDG_STATE_HOME/quickintosh/window-controls and are validated
against process start time, UID, boot and graphical session before use.

Regression coverage includes private nested Hyprland tests of shared controls,
correct window targeting, workarea reservations, geometry, Dock restoration,
keyboard activation, Calculator modes and scrolling, Activity Monitor controls,
and native Finder maximize/restore. The Qt/GTK tests include multiple scale factors.
Physical phone pairing and behavior on other machines require target-device testing.

## Windowed zoom for Quickintosh apps

On the bundled Hyprland 0.57 desktop, the contour plugin keeps the main
windows of Settings, Finder, Activity Monitor, App Store and the
installer in maximize mode for both zoom and fullscreen. The bundled App Store
is identified by its Bazaar app ID and initial title. Other Bazaar windows,
media viewers and unrelated apps retain their usual fullscreen behavior.
It leaves at least 15 logical pixels on each side and 10 above and below
inside the usable monitor area. Existing gaps count toward these distances.
The apps keep their headers and all four rounded corners. The green button,
header double-click, Zoom, F11 and the desktop shortcuts share the same
restore rectangle. Transient dialogs and file choosers retain native behavior.
Calculator rejects zoom and fullscreen requests to keep its mode-specific size. The history
button, View menu and Ctrl+H still toggle history independently of zoom.

Run `tests/test_windowed_zoom_ui.py` on a fresh private Hyprland display with
the private runtime, display, instance, Quickshell and bundle variables listed
in the test. Pass `--contour` to the GTK maximize fixture for the bundled
behavior. Without the plugin that fixture checks native maximize.

## Automatic title bars

Choose **Appearance → Title bars and window controls → Title Bar Mode** or
**Windows & Effects → Window title bars**. Both pages change the same preference.

- **Disabled** turns off automatic bars. Explicit Dock choices still apply.
- **Automatic** (default) follows what each window asks for, through either
  Wayland decoration protocol. A window that asks to draw its own frame, such as
  a browser or a GTK application with a header bar, or that asks for nothing,
  gets no second title bar. An X11 window gets one unless it requests no border
  or a floating layout. For an application left without any, choose
  **Options → Always Show** in its Dock menu.
- **All Main Windows** also includes clients that draw their own frame, such as
  browsers with integrated tabs. This can duplicate their controls.

The compositor checks each window when it opens or changes its class or frame
negotiation. It excludes child, modal, transient and non-focusable windows,
utility surfaces and integrated desktop controls. It does not save a guess
about one window as a rule for the entire application. A mode change also
updates open windows. The plugin checks the compositor ABI on load.

The bar follows the system appearance, including
scheduled light and dark transitions. Its default height is 30 logical pixels.
Choose the current title, the application name or no title. The icon is optional.
Height, opacity, corner radius, blur, Liquid Glass and double-click zoom are
independent preferences. By default the title bar is a light tint over the
window's own Liquid Glass, which HyprGlass draws up through the title, so it
shares the body's blur, refraction and rim. With Liquid Glass off, the title
uses the compositor blur. Raise the opacity for a solid title bar. Reducing
transparency or raising contrast makes the title bar opaque.
Reset restores the title bar defaults.

The bundled Hyprland decoration reserves space above the client. It uses the
same PNG controls as the desktop, hides in fullscreen, and routes minimization
through the shell's window manager.

## Title bars for other applications

**Dock → right-click an application → Options → Title Bar** offers **Follow
System**, **Always Show** and **Always Hide**. Follow System removes the
override. Always Hide suppresses even an automatic bar. Always Show adds a
bar to an eligible main window when the automatic policy leaves it out.
It cannot remove controls drawn inside an application.

The same plugin draws it: 30 logical pixels, the title in the centre, the window's
own corner radius. The bar is a tint in the system's appearance over the window's
Liquid Glass, strong enough to keep the title readable on any wallpaper. HyprGlass
normally leaves out a window that is fully opaque; with a title bar it draws the
glass for the bar alone, with the optics of the whole window. A window without
Liquid Glass gets the compositor's blur, and one that has neither a solid bar. All
bars are solid with reduced transparency or increased contrast, and when Liquid
Glass and Blur are both off in **Appearance → Rendering and widgets → Effects**.

Dragging the bar moves the window, a double-click maximizes it, and it hides in
fullscreen. The frame of a floating window keeps its size: the bar takes its height
from the content and returns it when it is switched off. A new window that would
open with its bar under the menu bar is moved below it.

Explicit choices are stored in `windows.titleBars` and `windows.hiddenTitleBars` in
`~/.config/quickintosh/core/settings-preferences.json`, with the window classes it
covers. A class seen for the first time is added when such a window opens, so the
choice can be made before the application runs. Programs that share one class, such
as Electron applications started without a class of their own, share the choice.
See the [performance measurements](reviews/TITLE-BARS-20261227.md) for the private desktop test.

`tests/check_title_bar_glass_ui.py` compares the bars of an opaque and a translucent
client over black, white and coloured ground, and their contrast.

## Liquid Glass of one application

**Dock → right-click an application → Options → Liquid Glass** is checked for every
application. Without the check its windows, title bar included, show the
compositor's blur instead; opacity, shadow and corners stay. Every application with
windows has the entry, also Finder, Settings and Calculator.

The choice is stored like the title bars, in `windows.withoutGlass`. The plugin puts
HyprGlass's own tag `hyprglass_disabled` on the windows when they open, so they never
appear with glass first, and a reload of the configuration does not bring it back.
A material chosen under **Windows & Effects** for the same application is a separate
rule: **No glass** there stays in force, any other one yields to the Dock's choice.

## Windows stay below the menu bar

**Appearance → Advanced Settings → Windows & Effects → Window Management → Keep
windows below the menu bar** is on by default. The top of a window that is dragged,
or resized at its upper edge, stops at the menu bar, title bar included. The sides
and the lower edge stay free. With a hidden menu bar the edge of the screen is the
limit. The screen under the pointer decides, so a window can still be dragged to a
display above. Moving a window that is already under the bar brings it back. Tiled
windows, commands that place a window, and the Canvas mode are not limited.

`tests/check_title_bars_ui.py` runs both in a private Hyprland with a real pointer.

## Maximize state

An application's own maximize button asks for the opposite of what the application
believes, so it has to know the state. Hyprland 0.57 never tells X11 windows, and
ignores the request to restore a window that was maximized from outside, by the menu
bar or a shortcut. `quickintosh-terminal` closes both gaps on every change of the
state. A maximized window that is dragged is restored under the pointer, which keeps
hold of the same place in its header (`binds.drag_center_window = false`), and can be
maximized again at once. `tests/check_maximize_ui.py` covers every order of button,
zoom and drag for a Wayland and an X11 client with the installed configuration.
