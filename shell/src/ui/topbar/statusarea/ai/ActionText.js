.pragma library

// A fenced response and a provider call share the same approval queue.
function parse(message) {
    const requests = []
    const fence = /```(run|read|write|edit)(?=\s)([^\n]*)\n([\s\S]*?)```/g
    let match
    while ((match = fence.exec(message))) {
        const type = match[1]
        const body = match[3].replace(/\r?\n$/, "")
        if (type === "read" || type === "run") {
            const cmd = body.trim()
            if (cmd) requests.push({type, cmd})
            continue
        }
        const target = /(?:^|\s)path=(\S+)/.exec(match[2])
        if (!target) continue
        const path = target[1]
        if (type === "write") {
            requests.push({type, path, newContent: body})
            continue
        }
        const edits = []
        const change = /<<<OLD\r?\n([\s\S]*?)\r?\n===\r?\n([\s\S]*?)\r?\n>>>/g
        let pair
        while ((pair = change.exec(body))) edits.push({oldText: pair[1], newText: pair[2]})
        if (edits.length) requests.push({type, path, edits})
    }
    return requests
}

function replaceBlocks(original, edits) {
    const missed = []
    let text = original
    edits.forEach((pair, index) => {
        const at = text.indexOf(pair.oldText)
        if (at < 0) missed.push(index + 1)
        else text = text.slice(0, at) + pair.newText + text.slice(at + pair.oldText.length)
    })
    return {text, missed, count: edits.length - missed.length}
}

function protectedFile(path) {
    if (!path.startsWith("/")) return ""
    const parts = []
    for (const part of path.split("/")) {
        if (part === "..") parts.pop()
        else if (part && part !== ".") parts.push(part)
    }
    if (parts[0] === "boot") return "/boot"
    if (parts[0] === "etc" && ["passwd", "shadow", "sudoers"].includes(parts[1]))
        return "/etc/" + parts[1]
    return ""
}

// These checks supplement manual approval. They are not a shell sandbox.
const restrictions = [
    [/:\(\)\s*\{\s*:\s*\|\s*:\s*&\s*\}\s*;\s*:/, "fork bomb"],
    [/(?:^|\s)mkfs(?:\.\w+)?(?:\s|$)/i, "formatage de partition/disque"],
    [/(?:^|\s)dd\b.*\bof=\/dev\/(?:sd|nvme|hd|vd)/i, "écriture brute sur un disque entier"],
    [/>\s*\/dev\/(?:sd|nvme|hd|vd)[a-z0-9]*\b/i, "écriture directe sur un périphérique disque"],
    [/^(?:sudo\s+)?userdel\b/i, "suppression d'un compte utilisateur système"],
    [/^(?:sudo\s+)?passwd\b/i, "modification d'un mot de passe système"],
    [/\bchmod\s+(?:-[a-z]*r[a-z]*\s+)?000\s+\/(?:\s|$)/i, "retrait de tous les droits sur la racine"],
    [/\bchown\s+.*-r.*\s+\/(?:\s|$)/i, "changement de propriétaire récursif sur la racine"],
    [/>\s*\/etc\/(?:passwd|shadow|sudoers)\b/i, "écrasement d'un fichier système sensible"],
    [/\bwipefs\b/i, "effacement des signatures de systèmes de fichiers"]
]

// Check the union first, so normal requests do not walk the entire rule table.
const flagged = new RegExp(restrictions.map(rule => rule[0].source).join("|"), "i")

function commandRisk(line) {
    const command = line.trim()
    if (/\brm\b/i.test(command) && /-[a-z]*r/i.test(command) && /-[a-z]*f/i.test(command)) {
        const target = /(?:^|\s)(\/(?:boot|etc|dev|usr|bin|sbin|lib|sys|proc)?)\/?(?=\*|\s|$)/.exec(command)
        if (target) return ["suppression récursive forcée dans ", target[1]]
        if (/(?:^|\s)(?:~|\$home)\/?(?:\s|$)/i.test(command))
            return ["suppression récursive forcée du dossier personnel entier", ""]
    }
    if (!flagged.test(command)) return null
    for (const rule of restrictions) {
        if (rule[0].test(command)) return [rule[1], ""]
    }
    return null
}
