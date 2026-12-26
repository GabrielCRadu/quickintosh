// The order of the controls also determines the order of fields sent to Hyprland.
function controls(translate) {
    function range(key, title, value, maximum, minimum = 0, type = "float") {
        return {key, label: translate(title), def: value, min: minimum, max: maximum, type}
    }
    function flag(key, title, value) {
        return {key, label: translate(title), type: "bool", def: value}
    }
    function preset(id, name, help) {
        return {id, name: translate(name), description: translate(help), variant: id, overrides: {}}
    }
    const facets = [
        range("glass.refraction", "Réfraction", 20, 20),
        range("glass.roughness", "Rugosité", 1, 1),
        range("glass.size", "Taille du motif", 40, 512, 4)
    ]
    return {
        base: [
            range("size", "Taille du flou", 8, 50, 1, "int"),
            range("passes", "Passes", 3, 10, 1, "int"),
            range("noise", "Bruit", .0117, 1),
            range("brightness", "Luminosité", 1, 2),
            range("contrast", "Contraste", .8916, 2),
            range("vibrancy", "Vibrance", .1696, 1),
            range("vibrancy_darkness", "Vibrance des zones sombres", 0, 1),
            flag("xray", "Flou xray", false),
            flag("new_optimizations", "Optimisations du flou", true),
            flag("popups", "Flou des menus contextuels", false)
        ],
        profiles: [
            preset("kawase", "Flou classique", "Kawase, le flou par défaut de Hyprland."),
            preset("haze", "Brume", "Flou diffus à reflets nacrés."),
            preset("frost", "Givre", "Flou en cristaux de glace."),
            preset("prism", "Prisme", "Réfraction en facettes triangulaires."),
            preset("aurora", "Aurore", "Voiles de lumière animés.")
        ],
        variants: {
            kawase: [], frost: [], prism: facets,
            haze: [
                range("haze.intensity", "Intensité du voile", .35, 1),
                range("haze.iridescence", "Iridescence", .7, 1)
            ],
            aurora: [
                range("aurora.intensity", "Intensité de l'aurore", .35, 1),
                range("aurora.speed", "Vitesse", 1, 10)
            ].concat(facets)
        },
        material: [
            ["refractionWidth", "Réfraction", 18, 60],
            ["magnifyGlassStrength", "Grossissement", .1, .5],
            ["rgbDriftStrength", "Dispersion chromatique", 12, 30],
            ["highlightWidth", "Largeur du reflet", 3.5, 12],
            ["highlightStrength", "Intensité du reflet", .1, 1],
            ["saturation", "Saturation", 1.33, 2.5],
            ["materialOpacity", "Opacité du matériau", 1, 1],
            ["centerOpacity", "Opacité du centre", .98, 1],
            ["blurRadius", "Rayon de flou", 1, 8],
            ["tintAlpha", "Teinte du verre", -1, .9],
            ["surfaceAlpha", "Opacité en flou Hyprland", -1, 1]
        ].map(([key, label, def, max]) => ({key, label: translate(label), def, min: 0, max}))
    }
}

function palettes() {
    function solid(light) {
        const channel = light ? 0 : 1
        const ink = alpha => Qt.rgba(channel, channel, channel, alpha)
        const edge = ink(.098)
        return {
            accent: light ? "#0088ff" : "#0091ff", onAccent: "#ffffff",
            window: light ? "#ececec" : "#323232", panel: light ? "#f4f4f4" : "#282828",
            card: light ? "#ffffff" : ink(.06),
            textPrimary: ink(.847), textSecondary: ink(light ? .498 : .549),
            textTertiary: ink(light ? .259 : .247), textQuaternary: edge,
            panelRim: edge, cardRim: edge, controlRim: edge, separator: edge,
            fillSubtle: ink(light ? .05 : .07), fillControl: ink(light ? .07 : .10),
            fillHover: ink(light ? .06 : .08), fillRow: ink(light ? .04 : .05),
            controlTrack: ink(light ? .12 : .16), scrollbar: ink(.35),
            shadow: Qt.rgba(0, 0, 0, light ? .18 : .45)
        }
    }
    const glass = {
        accent: "#1c7aff", onAccent: "#ffffff", window: "#0d0d0d", panel: "#30161616",
        card: "#18000000", panelRim: "#20ffffff", cardRim: "#20ffffff",
        textPrimary: "#ffffff", textSecondary: "#a0ffffff", textTertiary: "#80ffffff",
        textQuaternary: "#50ffffff", separator: "#18ffffff", controlRim: "#14ffffff",
        fillSubtle: "#12ffffff", fillControl: "#18ffffff", fillHover: "#10ffffff",
        fillRow: "#0cffffff", controlTrack: "#20000000", scrollbar: "#50ffffff", shadow: "#40000000"
    }
    return {light: solid(true), dark: solid(false), glass}
}

// Only declared options may cross the boundary into compositor configuration.
function resolve(specs, saved) {
    const values = {}
    for (const spec of specs) {
        const value = saved?.[spec.key]
        const valid = spec.type === "bool" ? typeof value === "boolean" : Number.isFinite(value)
        values[spec.key] = valid ? value : spec.def
    }
    return values
}

function blurTable(values, variant) {
    const groups = new Map()
    const entries = []
    for (const [path, value] of Object.entries(values)) {
        const [section, field] = path.split(".")
        if (!field) entries.push(section + " = " + value)
        else {
            if (!groups.has(section)) groups.set(section, [])
            groups.get(section).push(field + " = " + value)
        }
    }
    groups.forEach((fields, name) => entries.push(name + " = { " + fields.join(", ") + " }"))
    entries.push("enabled = true", "variant = " + JSON.stringify(variant))
    return "{ " + entries.join(", ") + " }"
}

function compositor(values, profile, active, inactive, layers, popups, threshold) {
    const a = active.toFixed(2)
    const b = inactive.toFixed(2)
    const options = blurTable(values, profile)
    const lines = [
        `hl.config({ decoration = { active_opacity = ${a}, inactive_opacity = ${b}, blur = ${options} } })`,
        "pcall(function() if _G.quickintosh_rule then _G.quickintosh_rule:set_enabled(false) end end)",
        `_G.quickintosh_rule = hl.window_rule({ name = "quickintosh-blur-@TS@", match = { class = ".*" }, opacity = "${a} override ${b} override 1.0 override" })`,
        "pcall(function() for _, r in ipairs(_G.quickintosh_layers or {}) do r:set_enabled(false) end end)",
        "_G.quickintosh_layers = {}"
    ]
    for (const name of layers) {
        const match = `name = "quickintosh-layer-${name}-@TS@", match = { namespace = "quickshell:${name}" }`
        const style = `blur = true, blur_popups = ${popups}, ignore_alpha = ${threshold.toFixed(2)}`
        lines.push(`table.insert(_G.quickintosh_layers, hl.layer_rule({ ${match}, ${style} }))`)
    }
    return lines.join("\n") + "\n"
}
