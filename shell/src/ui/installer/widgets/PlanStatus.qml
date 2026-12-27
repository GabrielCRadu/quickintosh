import QtQuick
import qs.services

IRow {
    id: status
    required property bool overview

    icon: overview ? "settings/widgets.svg" : ""
    title: overview ? I18n.tr("Dépendances") : I18n.tr("État")
    subtitle: {
        if (InstallerState.planBusy)
            return I18n.tr("Vérification de ce qui est installé…")
        if (!InstallerState.plan) {
            const reason = InstallerState.planError
            return I18n.tr("Impossible de lire la liste des dépendances") + (reason ? " : " + reason : "")
        }
        // A manual plan also has zero missing packages, but no automatic diagnosis.
        if (!InstallerState.plan.supported)
            return I18n.tr("Distribution non gérée : installe les paquets avec ton gestionnaire de paquets")
        if (InstallerState.missing)
            return InstallerState.missing + " " + I18n.tr("paquet(s) manquant(s)")
        return I18n.tr("Tout ce dont Quickintosh a besoin est installé")
    }

    IButton {
        visible: status.overview && InstallerState.missing > 0
        text: I18n.tr("Installer…")
        onClicked: Qt.callLater(() => InstallerState.requestPage("DependenciesPage"))
    }
    IButton {
        enabled: !InstallerState.planBusy
        text: I18n.tr("Revérifier")
        onClicked: InstallerState.runPlan()
    }
}
