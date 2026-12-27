pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: settings

    // These names are shared with the standalone settings application.
    readonly property var fields: ["provider", "cloudModel", "ollamaModel", "ollamaHost",
                                   "whisperModel", "whisperLang", "systemPrompt"]
    readonly property string folder: Quickshell.env("HOME") + "/.config/macos-shell"
    property string provider: "anthropic"
    property string cloudModel: "claude-sonnet-5"
    property string systemPrompt
    property var customProviders: []
    property string whisperLang: "fr"
    property string whisperModel: "base"
    property string whisperModelPath
    property string ollamaHost: "http://localhost:11434"
    property string ollamaModel
    property var ollamaModels: []

    property bool keysLoaded: false
    property bool keyringAvailable: false
    property var credentials: ({})
    readonly property string attribute: "quickshell-ai-provider"

    function set(name, value) {
        if (!fields.includes(name)) return
        settings[name] = value
        debounce.restart()
    }

    function removeCustomProvider(name) {
        customProviders = customProviders.filter(entry => entry.id !== name)
        debounce.restart()
    }

    function addCustomProvider(name, url, protocol, modelName) {
        const entry = {id: name, endpoint: url, format: protocol, model: modelName}
        customProviders = customProviders.filter(item => item.id !== name).concat([entry])
        debounce.restart()
    }

    function getKey(name) {
        const value = credentials[name]
        return typeof value === "string" ? value : ""
    }

    function setKey(name, value) { changeCredential(name, value) }
    function removeKey(name) { changeCredential(name, null) }

    function changeCredential(name, value) {
        const updated = Object.assign({}, credentials)
        if (value === null) delete updated[name]
        else updated[name] = value
        credentials = updated
        if (!keyringAvailable) {
            debounce.restart()
            return
        }
        const action = value === null ? ["clear"] : ["store", "--label=Quickshell AI panel key"]
        const task = request.createObject(settings, {
            command: ["secret-tool"].concat(action, [attribute, name]),
            input: value
        })
        task.running = true
    }

    // Keep values out of process arguments, even when the keyring is unavailable.
    Component {
        id: request
        Process {
            id: job
            property var input: null
            stdinEnabled: input !== null
            onStarted: {
                if (input === null) return
                write(input)
                stdinEnabled = false
            }
            onExited: code => {
                if (code !== 0) console.warn("AI preferences: write failed", code)
                job.destroy()
            }
        }
    }

    Process {
        id: probe
        command: ["sh", "-c", "mkdir -p -- \"$1\" && command -v secret-tool >/dev/null", "ai", settings.folder]
        running: true
        onExited: code => {
            settings.keyringAvailable = code === 0
            preferences.path = settings.folder + "/ai.json"
        }
    }

    FileView {
        id: preferences
        property bool initial: true
        watchChanges: true
        onFileChanged: reload()
        onLoadFailed: if (initial) apply({})
        onLoaded: {
            let data
            try { data = JSON.parse(text()) } catch (_) { data = null }
            apply(data || {})
        }
        function apply(data) {
            if (debounce.running && !initial) return
            for (const name of settings.fields) {
                if (typeof data[name] === "string") settings[name] = data[name]
            }
            if (!initial) return
            initial = false
            if (Array.isArray(data.customProviders))
                settings.customProviders = data.customProviders.filter(p => p && typeof p.id === "string")
            if (settings.keyringAvailable) {
                lookup.pending = ["anthropic", "openai", "google"].concat(settings.customProviders.map(p => p.id))
                lookup.next()
            } else {
                if (data.keys && typeof data.keys === "object") settings.credentials = data.keys
                settings.keysLoaded = true
            }
        }
    }

    Process {
        id: lookup
        property var pending: []
        property var found: ({})
        function next() {
            if (!pending.length) {
                settings.credentials = found
                settings.keysLoaded = true
                return
            }
            exec(["secret-tool", "lookup", settings.attribute, pending[0]])
        }
        stdout: StdioCollector {
            onStreamFinished: {
                const name = lookup.pending.shift()
                const secret = text.replace(/\n$/, "")
                if (secret.length) lookup.found[name] = secret
                Qt.callLater(lookup.next)
            }
        }
    }

    Timer {
        id: debounce
        interval: 800
        onTriggered: {
            if (!settings.keysLoaded) {
                restart()
                return
            }
            const data = {customProviders: settings.customProviders}
            for (const name of settings.fields) data[name] = settings[name]
            if (!settings.keyringAvailable) data.keys = settings.credentials
            const save = request.createObject(settings, {
                input: JSON.stringify(data),
                command: ["sh", "-ec", 'umask 077; tmp=$(mktemp "$1.XXXXXX"); trap \'rm -f "$tmp"\' EXIT; cat > "$tmp"; mv -f "$tmp" "$1"',
                          "ai", preferences.path]
            })
            save.running = true
        }
    }

    function refreshOllamaModels() {
        if (!catalog.running) catalog.running = true
    }

    Process {
        id: catalog
        command: ["sh", "-c", "command -v ollama >/dev/null && exec ollama list 2>/dev/null"]
        stdout: StdioCollector {
            onStreamFinished: {
                const names = text.split("\n").slice(1).map(row => row.trim().split(/\s+/)[0]).filter(Boolean)
                settings.ollamaModels = names
                if (names.length && !names.includes(settings.ollamaModel))
                    settings.set("ollamaModel", names[0])
            }
        }
    }

    // Who shows the list of models now.
    property int viewers: 0
    readonly property bool viewed: viewers > 0
    onViewedChanged: if (viewed) settings.refreshOllamaModels()
    onKeysLoadedChanged: if (keysLoaded) settings.refreshOllamaModels()
    Timer { interval: 30000; running: settings.viewed && settings.keysLoaded; repeat: true; onTriggered: settings.refreshOllamaModels() }
}
