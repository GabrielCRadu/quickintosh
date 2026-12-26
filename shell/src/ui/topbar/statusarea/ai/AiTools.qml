import QtQuick
import Quickshell
import Quickshell.Io
import qs.services
import "ActionText.js" as Actions

Scope {
    id: approvals

    property var resultCallback
    property var blockedCallback
    property var queue: []
    readonly property var current: queue[0] ?? null
    readonly property bool busy: runningJob !== null
    property var runningJob: null
    property int generation: 0

    function parseActions(content) {
        return offer(Actions.parse(content))
    }

    function enqueueFromToolCall(name, args) {
        const request = AiToolSchema.toAction(name, args)
        return !!request && offer([request]) === 1
    }

    function offer(requests) {
        const accepted = []
        for (let i = 0; i < requests.length; ++i) {
            const item = requests[i]
            const fileChange = item.type === "edit" || item.type === "write"
            const value = fileChange ? item.path : item.cmd
            if (typeof value !== "string" || !value.trim() || value.includes("\u0000")) continue
            let reason = ""
            if (item.type === "run") {
                const risk = Actions.commandRisk(value)
                if (risk) reason = I18n.tr(risk[0]) + risk[1]
            } else if (fileChange) {
                const location = Actions.protectedFile(value)
                if (location) reason = I18n.tr("écriture dans un fichier/dossier système protégé (") + location + ")"
            }
            if (!reason) accepted.push(item)
            else if (blockedCallback) blockedCallback(fileChange ? item.type + " " + value : value, reason)
        }
        if (accepted.length) queue = queue.concat(accepted)
        return accepted.length
    }

    function clearQueue() {
        // A result from the previous conversation must never consume the next request.
        ++generation
        queue = []
    }

    function dequeue() {
        if (!busy && current) queue = queue.slice(1)
    }

    function deliver(message) {
        dequeue()
        if (resultCallback) resultCallback(message)
    }

    function rejectCurrent() {
        if (busy || !current) return
        const summary = current.type + ": " + (current.path ?? current.cmd)
        deliver(I18n.tr("(action rejetée par l'utilisateur : ") + summary + ")")
    }

    function approveCurrent() {
        if (busy || !current) return
        const item = current
        switch (item.type) {
        case "run":
            launch(["sh", "-c", item.cmd])
            break
        case "read":
            launch(["head", "-c", "20000", "--", item.cmd])
            break
        case "write":
            save(item.path, item.newContent, "Fichier écrit : " + item.path)
            break
        case "edit":
            launch(["cat", "--", item.path], null, (code, text, error) => {
                if (code !== 0) {
                    deliver("Échec de lecture de " + item.path + " avant édition :\n" + error.trim())
                    return
                }
                const patch = Actions.replaceBlocks(text, item.edits)
                if (!patch.count) {
                    deliver("Échec : aucun des blocs 'edit' ne correspond au contenu actuel de " + item.path + ". Fichier non modifié.")
                    return
                }
                let report = "Fichier modifié : " + item.path + " (" + patch.count + "/" + item.edits.length + " remplacement(s) appliqué(s))"
                if (patch.missed.length) report += " — bloc(s) #" + patch.missed.join(", #") + " non trouvé(s), ignoré(s)"
                save(item.path, patch.text, report)
            })
            break
        }
    }

    function save(path, contents, report) {
        // Neither the payload nor the filename becomes part of the shell program.
        const writer = 'mkdir -p -- "$(dirname -- "$1")" && cat > "$1"'
        launch(["sh", "-c", writer, "save", path], contents,
               (code, text, error) => deliver(code === 0 ? report : "stderr: " + error.trim()))
    }

    function launch(argv, body = null, complete = null) {
        runningJob = worker.createObject(approvals, {
            command: argv, payload: body, receive: complete, ticket: generation
        })
        runningJob.running = true
    }

    Component {
        id: worker
        Process {
            id: job
            required property int ticket
            required property var payload
            required property var receive
            stdinEnabled: payload !== null
            onStarted: {
                if (payload === null) return
                write(payload)
                stdinEnabled = false
            }
            stdout: StdioCollector { id: output }
            stderr: StdioCollector { id: errors }
            onExited: code => {
                approvals.runningJob = null
                job.destroy()
                if (ticket !== approvals.generation) return
                if (receive) {
                    receive(code, output.text, errors.text)
                    return
                }
                const lines = []
                if (output.text.trim()) lines.push(output.text.trim())
                if (errors.text.trim()) lines.push("stderr: " + errors.text.trim())
                approvals.deliver(lines.join("\n") || "(aucune sortie)")
            }
        }
    }
}
