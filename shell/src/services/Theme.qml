pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.services
import "AppearanceModel.js" as Model

Singleton {
    id: root

    reloadableId: "theme"

    property bool applyToCompositor: false
    property bool settled: false
    property string lastError: ""

    readonly property var appearance: ShellConfig.options.appearance
    readonly property var controls: Model.controls(label => I18n.tr(label))
    readonly property var blurGeneral: controls.base
    readonly property var variantTable: controls.variants
    readonly property var glassSpecs: controls.variants.prism
    readonly property var blurPresets: controls.profiles
    readonly property var elementSpecs: controls.material
    readonly property var materialIndex: new Map(elementSpecs.map(spec => [spec.key, spec]))

    function presetById(name) {
        return blurPresets.find(profile => profile.id === name) ?? null
    }

    readonly property string rawMode: appearance.mode
    readonly property string rawPreset: appearance.blurPreset
    readonly property string mode: ["light", "dark"].includes(rawMode) ? rawMode : "glass"
    readonly property bool isGlass: mode === "glass"
    readonly property bool isLight: mode === "light"
    readonly property bool isDark: mode === "dark"
    readonly property var legacyPreset: rawMode.startsWith("blur:") ? presetById(rawMode.slice(5)) : null
    readonly property var blurPresetData: presetById(rawPreset) ?? legacyPreset
    readonly property string blurPreset: blurPresetData?.id ?? ""
    readonly property bool compositorBlur: !!blurPresetData
    readonly property bool gameMode: GameMode.enabled
    readonly property bool plainSurfaces: gameMode || compositorBlur || !RenderingState.glassEnabled
    readonly property real blurWindowOpacity: opacityFor(appearance.blurWindowOpacity)
    readonly property real blurWindowOpacityInactive: opacityFor(appearance.blurWindowOpacityInactive)
    readonly property var blurParams: appearance.blurParams
    readonly property var variantSpecList: variantTable[blurPreset] ?? []
    readonly property var resolvedBlur: Model.resolve(blurGeneral.concat(variantSpecList), blurParams)
    readonly property color blurSurface: monochrome(appearance.blurSurfaceAlpha)

    function opacityFor(value) { return Math.min(1, Math.max(.3, value)) }
    function monochrome(alpha) {
        const channel = isLight ? 1 : 0
        return Qt.rgba(channel, channel, channel, alpha)
    }

    readonly property var glassElements: [
        { id: "*", name: I18n.tr("All") },
        { id: "dock", name: I18n.tr("Dock") },
        { id: "spotlight", name: I18n.tr("Spotlight") },
        { id: "cc", name: I18n.tr("Control Center") },
        { id: "notifcenter", name: I18n.tr("Notifications") },
        { id: "notifpopup", name: I18n.tr("Banners", "glass") },
        { id: "osd", name: I18n.tr("OSD and alerts") },
        { id: "ai", name: I18n.tr("AI Assistant") },
        { id: "menus", name: I18n.tr("Menus") },
        { id: "power", name: I18n.tr("Power") }
    ]

    function glassDefault(key) {
        switch (key) {
        case "surfaceAlpha": return appearance.blurSurfaceAlpha
        case "tintAlpha": return isGlass ? 0 : isLight ? appearance.glassTintLight : appearance.glassTintDark
        default: return materialIndex.get(key)?.def ?? 0
        }
    }

    readonly property var fallbackTargets: ({"widget-editor": "menus", notifpopup: "notifcenter"})
    readonly property var materialValues: appearance.glassElements || ({})

    readonly property string glassSocket: Quickshell.env("XDG_RUNTIME_DIR") + "/quickintosh-glass-" + Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") + ".sock"
    property var previewGlass: null
    property bool sendingGlass: false
    signal glassEdited(string element, string key, real value)
    function receiveGlass(line) {
        try {
            const [element, key, value] = JSON.parse(line)
            if (!glassElements.some(item => item.id === element)) return
            const spec = materialIndex.get(key)
            if (!spec || typeof value !== "number" || !isFinite(value)) return
            const next = Object.assign({}, previewGlass || {})
            next[element] = Object.assign({}, next[element] || {}, {[key]:Math.max(spec.min, Math.min(spec.max, value))})
            previewGlass = next
            expireGlass.restart()
        } catch (_) {}
    }
    Timer { id: expireGlass; interval: 350; onTriggered: root.previewGlass = null }

    function glassValue(element, key) {
        const explicit = materialValues[element]?.[key]
        if (previewGlass) {
            const preview = previewGlass[element]?.[key]
            if (preview !== undefined) return preview
            const globalPreview = previewGlass["*"]?.[key]
            if (explicit === undefined && globalPreview !== undefined) return globalPreview
        }
        if (explicit !== undefined) return explicit
        const legacy = fallbackTargets[element]
        if (legacy && materialValues[legacy]?.[key] !== undefined) return materialValues[legacy][key]
        const globalValue = materialValues["*"]?.[key]
        if (globalValue !== undefined) return globalValue
        return element === "dock" && key === "blurRadius" ? 0 : glassDefault(key)
    }

    function glassOverridden(element, key) {
        return materialValues[element]?.[key] !== undefined
    }

    function setGlassParam(element, key, value) {
        const updated = Object.assign({}, materialValues)
        updated[element] = Object.assign({}, updated[element], { [key]: value })
        if (element === "*" && key === "tintAlpha" && updated.menus) {
            updated.menus = Object.assign({}, updated.menus)
            delete updated.menus.tintAlpha
        }
        if (sendingGlass) {
            glassEdited(element, key, value)
            ShellConfig.deferGlassWrite()
        }
        appearance.glassElements = updated
    }

    function resetGlassElement(element) {
        const updated = Object.assign({}, materialValues)
        delete updated[element]
        appearance.glassElements = updated
    }

    function glassTintFor(element) { return monochrome(glassValue(element, "tintAlpha")) }
    function surfaceFor(element) { return monochrome(gameMode ? .55 : glassValue(element, "surfaceAlpha")) }
    function setMode(value) { appearance.mode = value }
    function setAccent(value) { appearance.accentOverride = value }
    function resetBlurParams() { appearance.blurParams = ({}) }
    function setBlurPreset(name) {
        resetBlurParams()
        appearance.blurPreset = name
    }
    function setBlurParam(key, value) {
        appearance.blurParams = Object.assign({}, blurParams, { [key]: value })
    }
    function effective() { return Object.assign({}, resolvedBlur) }
    function blurValue(key) { return resolvedBlur[key] }

    readonly property var palettes: Model.palettes()
    readonly property var current: palettes[mode]
    readonly property color accent: appearance.accentOverride || current.accent
    readonly property color onAccent: current.onAccent
    readonly property color bar: "transparent"
    readonly property color glassTint: isGlass ? "transparent" : monochrome(glassDefault("tintAlpha"))
    readonly property color window: current.window
    readonly property color panel: current.panel
    readonly property color panelRim: current.panelRim
    readonly property color card: current.card
    readonly property color cardRim: current.cardRim
    readonly property color textPrimary: current.textPrimary
    readonly property color textSecondary: current.textSecondary
    readonly property color textTertiary: current.textTertiary
    readonly property color textQuaternary: current.textQuaternary
    readonly property color fillSubtle: current.fillSubtle
    readonly property color fillRow: current.fillRow
    readonly property color fillControl: current.fillControl
    readonly property color fillHover: current.fillHover
    readonly property color separator: current.separator
    readonly property color scrollbar: current.scrollbar
    readonly property color shadow: current.shadow
    readonly property color controlRim: current.controlRim
    readonly property color controlTrack: current.controlTrack

    function themed(item) {
        if (item?.Window?.window?.themed === false) return false
        for (let ancestor = item; ancestor; ancestor = ancestor.parent)
            if (ancestor.themed === false) return false
        return true
    }

    function ink(item, secondary) {
        if (themed(item)) return secondary ? textSecondary : textPrimary
        const palette = palettes.glass
        return secondary ? palette.textSecondary : palette.textPrimary
    }
    function useGlass(item) { return !plainSurfaces || !themed(item) }
    function pick(lightValue, legacy) { return isLight ? lightValue : legacy }
    function popup(legacy) { return MenuBarMetrics.submenuFill }
    function luma(c) { return .299 * c.r + .587 * c.g + .114 * c.b }
    function adaptBox(c) {
        return c.a < .45 && luma(c) > .5 ? Qt.rgba(0, 0, 0, .6 * c.a) : c
    }
    function boxColor(item, c) { return isLight && themed(item) ? adaptBox(c) : c }
    function boxRim(item, c) { return isLight && themed(item) ? Qt.rgba(0, 0, 0, c.a / 2) : c }

    readonly property var blurLayerNamespaces: ["dock", "globalmenu", "applemenu", "notifcenter", "notifpopup", "ai", "spotlight", "cc", "statusmenu", "about", "power", "reload-popup", "osd", "btbattery", "batteryosd", "switcher"]

    function layerIgnoreEffective() {
        let limit = appearance.layerIgnoreAlpha
        for (const target of glassElements)
            limit = Math.min(limit, glassValue(target.id, "surfaceAlpha") / 2)
        return Math.max(0, limit)
    }

    readonly property string blurSignature: !compositorBlur ? "" : Model.compositor(
        resolvedBlur, blurPreset, blurWindowOpacity, blurWindowOpacityInactive,
        appearance.blurLayers ? blurLayerNamespaces : [], appearance.blurLayerPopups,
        appearance.blurLayers ? layerIgnoreEffective() : 0)

    function blurPayload() { return blurSignature }

    function sync() {
        if (!applyToCompositor || (!compositorBlur && !appearance.blurApplied)) return
        appearance.blurApplied = compositorBlur
        hyprProc.running = false
        hyprProc.command = compositorBlur
            ? ["hyprctl", "eval", blurSignature.replace(/@TS@/g, String(Date.now()))]
            : ["hyprctl", "reload"]
        hyprProc.running = true
    }

    readonly property string iconTheme: isLight ? "MacTahoe-light" : "MacTahoe-dark"
    function applySystem() {
        if (!applyToCompositor) return
        systemProc.running = false
        systemProc.command = ["sh", Quickshell.shellDir + "/services/apply-appearance.sh", isLight ? "light" : "dark"]
        systemProc.running = true
    }

    function migrate() {
        if (!applyToCompositor || !rawMode.startsWith("blur:")) return
        if (legacyPreset) appearance.blurPreset = legacyPreset.id
        setMode("glass")
    }

    Process {
        id: hyprProc
        stdout: StdioCollector { id: response }
        stderr: StdioCollector { id: diagnostics }
        onExited: code => {
            const output = response.text.trim()
            const failure = diagnostics.text.trim() || (output !== "ok" ? output : "")
            root.lastError = failure || (code ? "hyprctl (" + code + ")" : "")
            root.appearance.blurStatus = root.lastError || output
            if (root.lastError) console.warn("Theme:", root.lastError)
        }
    }

    Process { id: systemProc }
    Timer { id: applyRules; interval: 150; onTriggered: root.sync() }
    Timer { id: applyColors; interval: 60; onTriggered: root.applySystem() }
    Timer { id: initialLoad; interval: 800; onTriggered: root.settled = true }

    // The signature covers the profile, opacity, layer rules and resolved controls.
    onBlurSignatureChanged: if (ShellConfig.ready) applyRules.restart()
    onModeChanged: if (settled) applyColors.restart()

    readonly property bool loaded: ShellConfig.ready
    onLoadedChanged: {
        if (!loaded) return
        migrate()
        applyRules.restart()
        initialLoad.restart()
    }
    Connections {
        enabled: root.compositorBlur
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded") applyRules.restart()
        }
    }
}
