import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import qs.ui.settings.widgets
import qs.ui.installer.widgets

ContentPage {
    id: page
    readonly property bool installing: InstallerState.busy && InstallerState.runKind === "install"

    ContentSection {
        title: I18n.tr("État")
        PlanStatus { overview: true }
        IRow {
            icon: "settings/launchpad.svg"; title: I18n.tr("Quickintosh")
            subtitle: InstallerState.installed ? I18n.tr("Installé") : I18n.tr("Pas encore installé")
        }
    }

    ContentSection {
        title: I18n.tr("Options")
        ConfigSwitch {
            text: I18n.tr("Démarrer le shell à la fin")
            description: I18n.tr("Démarre ou redémarre Quickshell après la copie des fichiers")
            checked: InstallerState.optLaunch
            onToggled: v => InstallerState.optLaunch = v
        }
    }

    CFText {
        Layout.fillWidth: true
        text: I18n.tr("L'installation copie le shell, les polices, les icônes, le curseur et la configuration Hyprland. Les fichiers existants sont sauvegardés avant et tes réglages sont conservés.")
        font.pixelSize: 12
        gray: true
        wrapMode: Text.WordWrap
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: 12
        RunButton {
            text: page.installing ? I18n.tr("Installation…") : (InstallerState.installed ? I18n.tr("Réinstaller Quickintosh") : I18n.tr("Installer Quickintosh"))
            onClicked: InstallerState.install()
        }
        CFText { text: InstallerState.notice; font.pixelSize: 12; gray: true; Layout.fillWidth: true; elide: Text.ElideRight }
    }

    BarProgress { running: page.installing }
    LogView { viewHeight: 220 }
}
