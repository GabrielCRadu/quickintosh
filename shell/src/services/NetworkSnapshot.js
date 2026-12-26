// nmcli terse output escapes both the field separator and the escape itself.
// Never trim the line: leading and trailing spaces are significant in an SSID.
function fields(line) {
    if (!line.includes("\\")) return line.split(":")
    const values = []
    let start = 0
    for (let i = 0; i < line.length; ++i) {
        if (line[i] === "\\") ++i
        else if (line[i] === ":") {
            values.push(unescapeField(line.slice(start, i)))
            start = i + 1
        }
    }
    values.push(unescapeField(line.slice(start)))
    return values
}

function unescapeField(value) {
    if (!value.includes("\\")) return value
    return value.replace(/\\([:\\])/g, "$1")
}

function accessPoints(text) {
    const result = new Map()
    const lines = text.split("\n")
    for (let i = 0; i < lines.length; ++i) {
        const line = lines[i]
        if (!line) continue
        // A six-octet BSSID normally produces five extra separators. Only
        // parse escape sequences individually for unusual SSIDs or formats.
        const raw = line.split(":")
        if (raw.length < 6 || !raw[3]) continue
        const standard = raw.length === 11 && !raw[3].includes("\\") && raw[4].endsWith("\\")
        const row = standard ? raw : fields(line)
        const ssid = row[3]
        if (!row[4]) continue
        const active = row[0] === "yes"
        const strength = parseInt(row[1], 10) || 0
        const earlier = result.get(ssid)
        if (earlier && (earlier.active || (!active && earlier.strength >= strength))) continue
        const bssid = standard ? raw.slice(4, 10).join(":").replace(/\\/g, "") : row[4]
        const security = (standard ? raw[10] : row[5]) || ""
        result.set(ssid, { ssid, active, strength, bssid, frequency: parseInt(row[2], 10) || 0,
                           security: security.replace(/\r$/, "") })
    }
    return result
}

function changed(before, after) {
    return before.bssid !== after.bssid || before.active !== after.active
        || before.security !== after.security || before.frequency !== after.frequency
        || Math.abs(before.strength - after.strength) >= 5
}

function devices(text) {
    let wireless = false
    let wired = false
    for (const line of text.split(/\r?\n/)) {
        if (!line) continue
        const [, type, state] = fields(line)
        if (type === "wifi") wireless = true
        if (type === "ethernet" && state === "connected") wired = true
    }
    return { wireless, wired }
}

function netmask(bits) {
    if (!/^\d+$/.test(bits) || Number(bits) > 32) return ""
    return [0, 8, 16, 24].map(offset => {
        const count = Math.min(8, Math.max(0, Number(bits) - offset))
        return (255 << (8 - count)) & 255
    }).join(".")
}

function addresses(text) {
    const [v4, router, , method4, v6, method6] = text.split(/\r?\n/).map(unescapeField)
    const [ipv4, prefix] = (v4 || "").split(",")[0].split("/")
    return {
        ipv4, subnet: netmask(prefix), router: router || "",
        ipv6: (v6 || "").split(/[,/]/)[0],
        method4: method4 === "auto" ? "Utilisation du DHCP" : method4 || "",
        method6: method6 === "auto" ? "Automatiquement" : method6 || ""
    }
}

const diagnostics = [
    [/802-11-wireless-security\.psk/i, "password", "Mot de passe invalide (8 à 63 caractères)"],
    [/(wi-fi|wireless) is disabled|rfkill/i, "radio", "Le Wi-Fi est désactivé"],
    [/no (wi-fi|suitable) device|not ready/i, "device", "Aucune carte Wi-Fi disponible"],
    [/not authorized|insufficient privileges|permission/i, "denied", "Permission refusée par NetworkManager"],
    [/no network with ssid|could not be found/i, "notfound", "Réseau introuvable ou hors de portée"],
    [/ip configuration|dhcp/i, "dhcp", "Connecté au routeur mais aucune adresse IP attribuée (DHCP)"],
    [/secrets were required|no secrets|supplicant took too long|authenticat/i, "password", "Mot de passe incorrect, réessayez"],
    [/timeout expired|timed out|took too long/i, "timeout", "La connexion a expiré : le routeur ne répond pas"]
]

function failure(raw, expired, translate) {
    const match = diagnostics.find(rule => expired ? rule[1] === "timeout" : rule[0].test(raw))
    if (match) return {reason: match[1], message: translate(match[2])}
    const line = raw.split(/\r?\n/).map(s => s.replace(/^\s*(Error|Erreur)\s*:\s*/i, "").trim()).find(Boolean)
    const detail = line && line.length > 120 ? line.slice(0, 117) + "…" : line
    return {reason: "unknown", message: detail ? translate("Échec de la connexion : ") + detail
                                               : translate("Échec de la connexion (cause inconnue)")}
}
