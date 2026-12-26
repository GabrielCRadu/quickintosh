import QtQuick
import QtQuick.Layouts
import qs.services
import qs.components
import qs.components.glass

ColumnLayout {
    id: wizard
    enum Stage { Welcome, Packages, Apply, Report }
    property int step: DepsStepper.Welcome
    readonly property bool installing: InstallerState.depsRunning
    readonly property bool canInstall: InstallerState.missing > 0 && !!InstallerState.plan?.supported
    readonly property string action: {
        switch (step) {
        case DepsStepper.Apply:
            if (installing) return I18n.tr("Installation…")
            return canInstall ? I18n.tr("Installer") : I18n.tr("Terminé")
        case DepsStepper.Report: return I18n.tr("Recommencer")
        default: return I18n.tr("Continuer")
        }
    }

    function advance() {
        if (installing) return
        switch (step) {
        case DepsStepper.Packages:
            if (InstallerState.plan) step = DepsStepper.Apply
            break
        case DepsStepper.Apply:
            if (canInstall) InstallerState.installDeps()
            else step = DepsStepper.Report
            break
        case DepsStepper.Report: step = DepsStepper.Welcome; break
        default: step = DepsStepper.Packages
        }
    }

    function packageList(summary) {
        const names = InstallerState.plan?.repo || []
        const message = summary ? I18n.tr("prérequis manquent encore") : I18n.tr("prérequis à installer")
        return [InstallerState.missing, message, ":", names.join(", ")].join(" ") + "."
    }

    function progressMessage() {
        if (installing) return action
        switch (InstallerState.depsResult) {
        case "failed":
            return I18n.tr("Une erreur est survenue (voir au-dessus). Rien de ce que tu avais n'a été supprimé.")
        case "cancelled":
            return I18n.tr("Annulé : rien n'a été installé.")
        }
        if (!InstallerState.plan) return ""
        if (!InstallerState.plan.supported)
            return I18n.tr("Cette distribution n'est pas gérée automatiquement : installe les éléments indiqués avec ton gestionnaire de paquets.")
        return canInstall ? packageList(false) : I18n.tr("Tout ce dont Quickintosh a besoin est déjà installé.")
    }

    Connections {
        target: InstallerState
        function onDepsRunningChanged() {
            if (InstallerState.depsResult === "ok" && !InstallerState.depsRunning)
                wizard.step = DepsStepper.Report
        }
    }

    component Description: CFText {
        gray: true
        font.pixelSize: 13
        wrapMode: Text.WordWrap
        Layout.fillWidth: true
    }

    spacing: 12
    Layout.fillWidth: true
    Row {
        spacing: 8
        Repeater {
            id: stages
            model: [I18n.tr("Introduction"), I18n.tr("Composants"),
                    I18n.tr("Installation"), I18n.tr("Résumé")]
            Row {
                id: heading
                required property int index
                required property string modelData
                readonly property bool upcoming: wizard.step < index
                readonly property bool current: wizard.step === index
                spacing: 6
                Rectangle {
                    color: heading.upcoming ? Theme.controlTrack : Theme.accent
                    radius: 10
                    width: 2 * radius
                    height: width
                    CFText {
                        color: heading.upcoming ? Theme.textSecondary : Theme.onAccent
                        font.pixelSize: 11
                        text: heading.index < wizard.step ? "✓" : heading.index + 1
                        anchors.centerIn: parent
                    }
                }
                CFText {
                    gray: !heading.current
                    font { weight: heading.current ? Font.DemiBold : Font.Normal; pixelSize: 12 }
                    text: heading.modelData
                    anchors.verticalCenter: parent.verticalCenter
                }
                Rectangle {
                    color: Theme.separator
                    width: 18
                    height: 1
                    visible: heading.index + 1 < stages.count
                    anchors.verticalCenter: parent.verticalCenter
                }
            }
        }
    }

    Description {
        visible: wizard.step === DepsStepper.Welcome
        text: [
            I18n.tr("Cela installe les programmes dont Quickintosh a besoin : Quickshell, images et liens, captures d'écran et contrôles système."),
            I18n.tr("Rien de ce que tu as déjà n'est remplacé : les paquets déjà présents restent tels quels."),
            I18n.tr("Ton mot de passe peut être demandé pendant l'installation.")
        ].join("\n\n")
    }
    ColumnLayout {
        spacing: 6
        visible: wizard.step === DepsStepper.Packages
        Layout.fillWidth: true
        CFText {
            gray: true
            font.pixelSize: 13
            visible: !InstallerState.plan || InstallerState.planBusy
            text: InstallerState.planBusy ? I18n.tr("Vérification de ce qui est installé…")
                                          : I18n.tr("Impossible de lire la liste des dépendances")
        }
        Repeater {
            model: InstallerState.plan ? InstallerState.groups : []
            RowLayout {
                id: group
                required property var modelData
                spacing: 8
                Layout.fillWidth: true
                CFText {
                    color: Theme.textPrimary
                    elide: Text.ElideRight
                    font.pixelSize: 13
                    text: I18n.tr(group.modelData.name)
                    Layout.preferredWidth: 170
                }
                Description {
                    font.pixelSize: 12
                    text: group.modelData.pkgs.map(name => {
                        const status = InstallerState.stateOf(name)
                        const prefix = status === "skipped" ? "– " : status === "installed" ? "✓ " : "• "
                        return prefix + name
                    }).join("   ")
                }
            }
        }
    }
    ColumnLayout {
        spacing: 8
        visible: wizard.step === DepsStepper.Apply
        Layout.fillWidth: true
        Description { text: wizard.progressMessage() }
        BarProgress { running: wizard.installing }
        BoxGlass {
            color: Theme.fillSubtle
            clip: true
            radius: 10
            implicitHeight: 140
            visible: output.text.length > 0
            Layout.fillWidth: true
            Flickable {
                id: viewport
                anchors { margins: 8; fill: parent }
                clip: true
                contentHeight: output.implicitHeight
                onContentHeightChanged: contentY = Math.max(contentHeight - height, 0)
                Text {
                    id: output
                    color: Theme.textSecondary
                    font { pixelSize: 11; family: "monospace" }
                    wrapMode: Text.WrapAnywhere
                    width: viewport.width
                    text: InstallerState.depsLog
                }
            }
        }
    }
    Description {
        visible: wizard.step === DepsStepper.Report
        text: InstallerState.missing ? wizard.packageList(true)
                                     : I18n.tr("Tout ce dont Quickintosh a besoin est installé.")
    }
    RowLayout {
        spacing: 8
        Layout.fillWidth: true
        Item { Layout.fillWidth: true }
        IButton {
            text: I18n.tr("Retour")
            onClicked: --wizard.step
            enabled: !wizard.installing
            visible: wizard.step === DepsStepper.Apply || wizard.step === DepsStepper.Packages
        }
        IButton {
            text: wizard.action
            onClicked: wizard.advance()
            enabled: !wizard.installing && (wizard.step !== DepsStepper.Packages || !!InstallerState.plan)
            main: true
        }
    }
}
