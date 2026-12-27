import QtQuick
import QtQuick.Layouts
import qs.components
import qs.services
import qs.ui.settings.widgets
import qs.ui.installer.widgets

ContentPage {
    component PackageList: Flow {
        id: list
        required property var packages
        Layout.fillWidth: true
        spacing: 6
        Repeater {
            model: list.packages
            Chip {
                required property string modelData
                text: modelData
                chipState: InstallerState.stateOf(modelData)
            }
        }
    }

    ContentSection {
        PlanStatus { overview: false }
    }

    ContentSection {
        title: I18n.tr("Installation guidée")
        DepsStepper {}
    }

    Repeater {
        model: InstallerState.plan && InstallerState.plan.supported ? InstallerState.groups : []

        ContentSection {
            id: _sec
            required property var modelData
            title: I18n.tr(_sec.modelData.name)

            CFText {
                Layout.fillWidth: true
                text: I18n.tr(_sec.modelData.about)
                font.pixelSize: 12
                gray: true
                wrapMode: Text.WordWrap
            }
            PackageList { packages: _sec.modelData.pkgs }
        }
    }

    ContentSection {
        title: I18n.tr("Autres")
        visible: InstallerState.otherPkgs.length > 0
        PackageList { packages: InstallerState.otherPkgs }
    }
}
