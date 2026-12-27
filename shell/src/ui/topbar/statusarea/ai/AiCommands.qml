pragma Singleton
import QtQuick
import Quickshell
import qs.services

Singleton {
    id: root

    readonly property var modelsByProvider: ({
        anthropic: ["claude-sonnet-5", "claude-opus-5", "claude-fable-5", "claude-haiku-4-5"],
        openai:    ["gpt-5.6-sol", "gpt-5.6-terra", "gpt-5.6-luna"],
        google:    ["gemini-3.6-flash", "gemini-3.5-flash", "gemini-3.5-flash-lite"],
        ollama:    []
    })

    readonly property var builtinProviders: Object.keys(modelsByProvider)
    readonly property var formats: ["anthropic", "openai-compat", "gemini"]
    readonly property var providers: builtinProviders.concat(AiConfig.customProviders.map(entry => entry.id))
    readonly property var verbs: ["list", "load", "new", "delete", "clear"]

    function command(name, args, description) {
        return {name, args, desc: I18n.tr(description)}
    }

    readonly property var commands: [
        command("model", "set <nom>", "Changer de modèle"),
        command("provider", I18n.tr("set <id> [key <clé>]"), "Changer de provider, avec clé optionnelle"),
        command("key", I18n.tr("set <provider> <clé> | remove <provider>"), "Définir ou supprimer une clé API"),
        command("add", I18n.tr("<id> <endpoint> <format> <modèle>"), "Ajouter un provider personnalisé"),
        command("chat", "list | load <id> | new | delete <id> | clear", "Gérer les conversations sauvegardées"),
        command("clear", "", "Effacer la conversation"),
        command("help", "", "Liste des commandes")
    ]

    function modelsFor(id) {
        if (id === "ollama") return AiConfig.ollamaModels
        if (builtinProviders.includes(id)) return modelsByProvider[id]
        const name = AiConfig.customProviders.find(entry => entry.id === id)?.model
        return name ? [name] : []
    }

    function needsKey(id) {
        return id !== "ollama" && !AiConfig.getKey(id)
    }

    function isSlashCommand(text) {
        return /^\s*\/\S/.test(text)
    }

    // Keep the fragment being typed separate from completed arguments.
    function suggest(text) {
        if (!text.startsWith("/")) return []
        const terms = text.slice(1).replace(/^\s+/, "").split(/\s+/)
        const fragment = terms.pop()
        const prefix = fragment.toLowerCase()
        if (!terms.length) {
            return commands.filter(c => c.name.startsWith(prefix)).map(c =>
                hint(c.name, c.desc, {label: "/" + c.name, terminal: !c.args}))
        }
        const verb = terms.shift().toLowerCase()
        const count = terms.length
        const action = terms[0]
        switch (verb) {
        case "add":
            switch (count) {
            case 0: return field(fragment, "<identifiant>", I18n.tr("ex : monprovider"), " ")
            case 1: return field(fragment, "<endpoint>", I18n.tr("URL complète de l'API"), " ")
            case 2: return formats.filter(f => f.startsWith(prefix)).map(f => hint(f))
            case 3: return field(fragment, I18n.tr("<nom du modèle>"))
            case 4: return submit("valider — ajoute " + action)
            }
            break
        case "chat":
            if (!count) return chatOptions(prefix)
            if (count === 1 && takesId(action)) return historyMatches(prefix)
            break
        case "model":
            if (!count) return keyword(prefix, "set", I18n.tr("<nom du modèle>"), I18n.tr("Changer de modèle"))
            if (action !== "set") break
            if (count === 1) return modelMatches(fragment)
            if (count === 2) return submit(I18n.tr("valider — modèle : ") + terms[1])
            break
        case "provider":
            if (!count) return keyword(prefix, "set", I18n.tr("<id> [key <clé>]"), I18n.tr("Changer de provider"))
            if (action !== "set") break
            if (count === 1) return providerMatches(prefix, "provider")
            if (count === 2) {
                const id = terms[1].toLowerCase()
                if (!needsKey(id)) return submit("valider — " + id + I18n.tr(" a déjà une clé"))
                return keyword(prefix, "key", I18n.tr("<clé>"), I18n.tr("Ajouter la clé API de ") + id + " maintenant")
            }
            if (terms[2] !== "key") break
            if (count === 3) return field(fragment, I18n.tr("<colle ta clé ici>"))
            if (count === 4) return submit(I18n.tr("valider — provider et clé prêts"))
            break
        case "key":
            if (!count) {
                const set = keyword(prefix, "set", I18n.tr("<provider> <clé>"), I18n.tr("Définir une clé API"))
                return set.concat(keyword(prefix, "remove", "<provider>", I18n.tr("Supprimer une clé API")))
            }
            if (action !== "set" && action !== "remove") break
            if (count === 1) return providerMatches(prefix, action)
            if (action === "remove") break
            if (count === 2) return field(fragment, I18n.tr("<colle ta clé ici>"))
            if (count === 3) return submit(I18n.tr("valider — clé enregistrée pour ") + terms[1])
        }
        return []
    }

    function hint(value, desc = "", extra = {}) {
        return Object.assign({value, label: value, sub: "", desc, insertSuffix: " ", freeform: false}, extra)
    }

    function keyword(prefix, name, sub, desc) {
        return name.startsWith(prefix) ? [hint(name, desc, {sub, label: name === "remove" ? I18n.tr(name) : name})] : []
    }

    function field(value, placeholder, desc = I18n.tr("puis Entrée"), suffix = "") {
        return [hint(value, desc, {label: value || placeholder, freeform: true, insertSuffix: suffix})]
    }

    function submit(desc) {
        return [hint("", desc, {label: I18n.tr("Entrée"), submitNow: true, insertSuffix: "", freeform: true})]
    }

    function unavailable(label, desc = "") {
        return [hint("", desc, {label, nonInsertable: true, insertSuffix: "", freeform: true})]
    }

    function takesId(action) {
        return action === "load" || action === "delete"
    }

    function chatOptions(prefix) {
        const descriptions = {
            list: I18n.tr("Voir les conversations sauvegardées"), load: "Charger une conversation",
            new: I18n.tr("Démarrer une nouvelle conversation"), delete: I18n.tr("Supprimer une conversation"),
            clear: I18n.tr("Supprimer tout l'historique")
        }
        return verbs.filter(v => v.startsWith(prefix)).map(v =>
            hint(v, descriptions[v], {terminal: !takesId(v), insertSuffix: takesId(v) ? " " : ""}))
    }

    function historyMatches(prefix) {
        const rows = AiChats.chats
        if (!rows.length) return unavailable(I18n.tr("Aucune conversation sauvegardée"))
        const matches = []
        for (const row of rows) {
            if (prefix && !row.id.toLowerCase().startsWith(prefix)) continue
            const date = new Date(row.updatedAt).toLocaleDateString()
            matches.push({value: row.id, label: row.title, desc: date, sub: "", insertSuffix: "", terminal: true, freeform: false})
        }
        return matches
    }

    function providerMatches(prefix, mode) {
        const options = []
        let saved = false
        for (const provider of providers) {
            if (provider === "ollama" && mode !== "provider") continue
            const missing = needsKey(provider)
            if (!missing) saved = true
            if (!provider.toLowerCase().startsWith(prefix)) continue
            if (mode === "remove") {
                if (!missing) options.push(hint(provider, I18n.tr("supprimer sa clé"), {terminal: true, insertSuffix: ""}))
            } else if (mode === "set") {
                options.push(hint(provider, missing ? I18n.tr("aucune clé") : I18n.tr("clé déjà définie — sera remplacée")))
            } else {
                const state = provider === AiConfig.provider ? "actif" : (missing ? I18n.tr("pas de clé") : "")
                options.push(hint(provider, state))
            }
        }
        return mode === "remove" && !saved ? unavailable(I18n.tr("Aucune clé enregistrée")) : options
    }

    function modelMatches(fragment) {
        const models = modelsFor(AiConfig.provider)
        const prefix = fragment.toLowerCase()
        const options = models.filter(name => name.toLowerCase().startsWith(prefix)).map(name =>
            hint(name, name === AiConfig.cloudModel ? I18n.tr("modèle actif") : "connu", {insertSuffix: ""}))
        if (AiConfig.provider !== "ollama")
            return options.concat(field(fragment, I18n.tr("<nom du modèle>"), I18n.tr("autre modèle (texte libre)")))
        if (!models.length) return unavailable(I18n.tr("Aucun modèle Ollama installé"), I18n.tr("essaie : ollama pull <modèle>"))
        return options.length ? options : unavailable(I18n.tr("Aucune correspondance"))
    }

    function validate(line) {
        const input = line.trim()
        if (!input.startsWith("/")) return {ok: false, error: "Commande vide"}
        const rest = input.slice(1).split(/\s+/)
        const cmd = rest.shift().toLowerCase()
        const error = problem(cmd, rest)
        return error ? {ok: false, error} : {ok: true, cmd, rest}
    }

    function problem(cmd, args) {
        const [action, value, option, last] = args
        const id = value?.toLowerCase()
        switch (cmd) {
        case "clear":
        case "help":
            break
        case "chat":
            if (!verbs.includes(action)) return "Syntaxe : /chat list | load <id> | new | delete <id> | clear"
            if (!takesId(action)) break
            if (!value) return "Syntaxe : /chat " + action + " <id>"
            if (!AiChats.chats.some(row => row.id === value)) return 'Conversation introuvable : "' + value + '"'
            break
        case "add":
            if (!action) return I18n.tr("Syntaxe : /add <id> <endpoint> <format> <modèle>")
            if (builtinProviders.includes(action.toLowerCase()))
                return '"' + action + '" est déjà un provider intégré, choisis un autre identifiant'
            if (!value || !/^https?:\/\//.test(value)) return I18n.tr("L'endpoint doit être une URL complète (http:// ou https://)")
            if (!formats.includes(option)) return 'Format inconnu : "' + (option || "") + '". Choisis parmi : ' + formats.join(", ")
            if (!last) return I18n.tr("Il manque le nom du modèle")
            break
        case "key":
            if (action === "remove") {
                if (!value) return "Syntaxe : /key remove <provider>"
                if (!AiConfig.getKey(id)) return I18n.tr('Aucune clé enregistrée pour "') + id + '"'
                break
            }
            if (action !== "set" || !value) return I18n.tr("Syntaxe : /key set <provider> <clé> ou /key remove <provider>")
            if (id === "ollama" || !providers.includes(id)) return 'Provider inconnu : "' + value + '"'
            if (!option) return I18n.tr("Il manque la clé. Syntaxe : /key set ") + id + I18n.tr(" <clé>")
            break
        case "provider":
            if (action !== "set" || !value) return I18n.tr("Syntaxe : /provider set <id> [key <clé>]")
            if (!providers.includes(id))
                return 'Provider inconnu : "' + value + '". Choisis parmi : ' + providers.join(", ") + " — ou ajoute-le avec /add"
            if (option && option !== "key") return "Syntaxe : /provider set " + value + I18n.tr(" key <clé>")
            if (option && !last) return I18n.tr("Il manque la clé après 'key'")
            break
        case "model":
            if (action !== "set" || !value) return "Syntaxe : /model set <nom>"
            if (AiConfig.provider === "ollama") {
                const requested = args.slice(1).join(" ")
                const list = AiConfig.ollamaModels
                if (!list.includes(requested)) {
                    const names = list.join(", ") || "aucun — installe-en un avec 'ollama pull <modèle>'"
                    return I18n.tr('Modèle Ollama inconnu : "') + requested + '". Modèles installés : ' + names
                }
            }
            break
        default:
            return "Commande inconnue : /" + cmd + " — essaie /help"
        }
        return ""
    }
}
