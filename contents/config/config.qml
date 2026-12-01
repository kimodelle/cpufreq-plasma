import QtQuick

import org.kde.plasma.configuration

ConfigModel {
    ConfigCategory {
        name: i18n("General")
        icon: "preferences-system"
        source: "../ui/configGeneral.qml"
    }
    ConfigCategory {
        name: i18n("Profiles")
        icon: "folder-favorites"
        source: "../ui/configProfiles.qml"
    }
    ConfigCategory {
        name: i18n("Information")
        icon: "cpu"
        source: "../ui/configInformation.qml"
    }
}
