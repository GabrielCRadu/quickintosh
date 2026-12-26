import QtQuick
import Quickshell.Hyprland
import qs.services

// How a widget looks: its own theme, or the one of all widgets, in the current light or dark mode.
QtObject {
    id: root

    required property var widgetData
    property bool themed: true

    readonly property var resolved: WidgetRegistry.resolve(root.widgetData)
    readonly property string requestedStyle: (root.widgetData.theme || "auto") === "auto" ? WidgetState.widgetStyle : root.widgetData.theme
    readonly property string style: root.requestedStyle === "auto" ? (Theme.isLight ? "light" : "dark")
        : root.requestedStyle === "dark" && root.widgetData.theme !== "dark" && !AppearanceState.iconDark ? "light" : root.requestedStyle
    readonly property bool colored: root.style === "color"
    readonly property string material: {
        if (root.colored) return "color"
        if (root.requestedStyle === "auto" && root.widgetData.material && root.widgetData.material !== "auto")
            return root.widgetData.material
        if (root.style === "transparent") return "transparent"
        if (["glass", "clear"].includes(root.style)) return "glass"
        return ["dark", "light", "tinted"].includes(root.style) ? "solid" : WidgetState.widgetMaterial
    }
    readonly property bool muted: root.widgetData.type !== "image" && root.style !== "color" && root.widgetData.dimWithDesktop === true
        && WidgetState.galleryZone === "" && (WidgetState.dimWidgets === "always" || (WidgetState.dimWidgets === "auto" && !!Hyprland.activeToplevel))

    readonly property WidgetPalette palette: WidgetPalette {
        fixedGlass: !root.themed && root.material === "glass"
        theme: root.style
        tintFill: root.tintFill
    }
    readonly property color fill: root.style === "tinted" ? tintFill : palette.background
    readonly property color tintFill: {
        const tint = WidgetState.effectiveWidgetTint
        return Qt.tint(AppearanceState.iconHigh, Qt.rgba(tint.r, tint.g, tint.b, 0.32))
    }
}
