pragma Singleton
import QtQuick
import Quickshell
import qs.services

Singleton {
    id: root

    readonly property var tools: [
        {
            name: "run",
            description: I18n.tr("Exécute une commande shell sur le système de l'utilisateur. L'utilisateur doit approuver avant exécution."),
            parameters: {
                type: "object",
                properties: {
                    command: { type: "string", description: I18n.tr("La commande shell à exécuter") }
                },
                required: ["command"]
            }
        },
        {
            name: "read",
            description: I18n.tr("Lit le contenu d'un fichier sur le système de l'utilisateur. L'utilisateur doit approuver avant lecture."),
            parameters: {
                type: "object",
                properties: {
                    path: { type: "string", description: I18n.tr("Chemin absolu du fichier à lire") }
                },
                required: ["path"]
            }
        },
        {
            name: "write",
            description: I18n.tr("Écrit un fichier ENTIER, l'écrase s'il existe déjà. L'utilisateur doit approuver avant écriture."),
            parameters: {
                type: "object",
                properties: {
                    path:    { type: "string", description: I18n.tr("Chemin absolu du fichier à écrire") },
                    content: { type: "string", description: I18n.tr("Contenu complet à écrire dans le fichier") }
                },
                required: ["path", "content"]
            }
        },
        {
            name: "edit",
            description: I18n.tr("Modifie une partie d'un fichier existant en remplaçant un texte exact par un autre. Le texte à remplacer doit correspondre EXACTEMENT (espaces, indentation) au contenu actuel du fichier, sinon l'édition échoue. L'utilisateur doit approuver avant modification."),
            parameters: {
                type: "object",
                properties: {
                    path:     { type: "string", description: I18n.tr("Chemin absolu du fichier à modifier") },
                    old_text: { type: "string", description: I18n.tr("Texte exact actuel à remplacer") },
                    new_text: { type: "string", description: I18n.tr("Texte de remplacement") }
                },
                required: ["path", "old_text", "new_text"]
            }
        }
    ]

    // Use the same required fields we advertise to providers. In particular,
    // missing content must not turn a malformed write into an empty file.
    function toAction(type, values) {
        const schema = tools.find(tool => tool.name === type)
        if (!schema || !values) return null
        if (!schema.parameters.required.every(key => typeof values[key] === "string")) return null
        switch (type) {
        case "run":
        case "read":
            return {type, cmd: type === "run" ? values.command : values.path}
        case "write":
            return {type, path: values.path, newContent: values.content}
        case "edit":
            const change = {oldText: values.old_text, newText: values.new_text}
            return {type, path: values.path, edits: [change]}
        default:
            return null
        }
    }
}
