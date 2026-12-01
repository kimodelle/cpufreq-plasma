/*
    SPDX-FileCopyrightText: 2026 kimodelle
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick
import QtQuick.Layouts

import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.plasmoid

import "../ui/cpufreq.js" as CpuFreq

KCM.SimpleKCM {
    id: page

    property alias cfg_restoreProfile: restoreProfile.checked
    property alias cfg_autoswitchEnabled: autoswitchEnabled.checked
    property alias cfg_batteryThreshold: batteryThreshold.value

    readonly property var profiles: CpuFreq.parseProfiles(plasmoid.configuration.profiles)

    function deleteProfile(name) {
        const list = CpuFreq.removeProfile(page.profiles, name);
        plasmoid.configuration.profiles = CpuFreq.serializeProfiles(list);
        if (plasmoid.configuration.activeProfile === name) {
            plasmoid.configuration.activeProfile = "";
        }
        if (plasmoid.configuration.acProfile === name) {
            plasmoid.configuration.acProfile = "";
        }
        if (plasmoid.configuration.batteryProfile === name) {
            plasmoid.configuration.batteryProfile = "";
        }
    }

    ColumnLayout {
        width: parent.width
        spacing: Kirigami.Units.smallSpacing

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("Profiles are created from the current settings in the widget popup. Profiles saved here can be assigned to AC and battery power.")
            wrapMode: Text.WordWrap
            opacity: 0.8
        }

        PlasmaComponents3.Label {
            text: i18n("Saved profiles:")
            font.bold: true
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Repeater {
                model: page.profiles
                delegate: RowLayout {
                    id: profileRow
                    required property var modelData
                    Layout.fillWidth: true

                    PlasmaComponents3.Label {
                        Layout.fillWidth: true
                        text: profileRow.modelData.name
                        font.bold: true
                    }

                    PlasmaComponents3.Label {
                        Layout.fillWidth: true
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                        text: CpuFreq.profileSummary(profileRow.modelData)
                        opacity: 0.7
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                        elide: Text.ElideRight
                    }

                    PlasmaComponents3.Button {
                        icon.name: "edit-delete"
                        text: i18n("Delete")
                        onClicked: page.deleteProfile(profileRow.modelData.name)
                    }
                }
            }

            PlasmaComponents3.Label {
                visible: page.profiles.length === 0
                text: i18n("No profiles saved yet.")
                opacity: 0.7
            }
        }

        Kirigami.FormLayout {
            Layout.fillWidth: true

            PlasmaComponents3.CheckBox {
                id: restoreProfile
                Kirigami.FormData.label: i18n("Startup:")
                text: i18n("Restore the last used profile at login (asks for administrator approval)")
            }

            Item {
                Kirigami.FormData.isSection: true
            }

            PlasmaComponents3.CheckBox {
                id: autoswitchEnabled
                Kirigami.FormData.label: i18n("Power events:")
                text: i18n("Switch profile automatically on AC and battery power")
            }

            PlasmaComponents3.ComboBox {
                id: acProfile
                Kirigami.FormData.label: i18n("On AC power:")
                implicitWidth: Kirigami.Units.gridUnit * 14
                implicitHeight: Kirigami.Units.gridUnit * 2.2
                enabled: autoswitchEnabled.checked
                model: [i18n("None")].concat(page.profiles.map((profile) => profile.name))
                currentIndex: Math.max(0, model.indexOf(plasmoid.configuration.acProfile))
                onActivated: (index) => plasmoid.configuration.acProfile = index === 0 ? "" : model[index]
            }

            PlasmaComponents3.ComboBox {
                id: batteryProfile
                Kirigami.FormData.label: i18n("On battery:")
                implicitWidth: Kirigami.Units.gridUnit * 14
                implicitHeight: Kirigami.Units.gridUnit * 2.2
                enabled: autoswitchEnabled.checked
                model: [i18n("None")].concat(page.profiles.map((profile) => profile.name))
                currentIndex: Math.max(0, model.indexOf(plasmoid.configuration.batteryProfile))
                onActivated: (index) => plasmoid.configuration.batteryProfile = index === 0 ? "" : model[index]
            }

            PlasmaComponents3.SpinBox {
                id: batteryThreshold
                Kirigami.FormData.label: i18n("Battery threshold (%):")
                from: 0
                to: 100
                editable: true
                enabled: autoswitchEnabled.checked
            }
        }

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("The battery profile is applied when unplugged at or below this charge level; the AC profile is applied otherwise.")
            wrapMode: Text.WordWrap
            opacity: 0.7
            font.pointSize: Kirigami.Theme.smallFont.pointSize
        }
    }
}
