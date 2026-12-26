.pragma library

// Index a snapshot once. Each package chip then needs a single lookup.
function summarize(plan, groups) {
    const states = new Map()
    const extra = new Set()
    if (plan?.supported) {
        const pending = plan.repo || []
        const present = plan.have || []
        for (const pkg of pending) states.set(pkg, "install")
        for (const record of plan.skipped || []) states.set(String(record).split("|", 1)[0], "skipped")
        for (const pkg of present) states.set(pkg, "installed")
        for (const pkg of present.concat(pending)) extra.add(pkg)
        for (const group of groups)
            for (const pkg of group.pkgs) extra.delete(pkg)
    }
    return { states, extra: Array.from(extra), missing: plan?.supported ? plan.repo?.length || 0 : 0 }
}

function plain(line) {
    return String(line).replace(/\r|\u001b\[[\d;]*[a-zA-Z]/g, "")
}

function severity(text) {
    if (text.startsWith("==>")) return "step"
    const prefix = text.trim()
    if (prefix.startsWith("[ok]") || /Termine\.|Quickshell lance|Aucun probleme detecte/.test(text))
        return "ok"
    if (prefix.startsWith("[!!]") || /missing:|falta:|manque :|unavailable|no disponible|indisponible|problem\(s\) to fix|probleme\(s\) a regler|problema\(s\) por resolver/.test(text))
        return "warn"
    return prefix.startsWith("[..]") || /^-\s/.test(prefix) ? "dim" : "n"
}

function readPlan(line) {
    try {
        const result = JSON.parse(line)
        if (typeof result?.supported !== "boolean") return null
        for (const key of ["have", "repo", "skipped"])
            if (result[key] != null && !Array.isArray(result[key])) return null
        return result
    } catch (_) {
        return null
    }
}

function outcome(code) {
    if (code === 0) return "ok"
    return [126, 127].includes(code) ? "cancelled" : "failed"
}
