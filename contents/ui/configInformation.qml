/*
    SPDX-FileCopyrightText: 2026 kimodelle
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick
import QtQuick.Layouts

import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3

KCM.SimpleKCM {
    id: page

    ColumnLayout {
        width: parent.width
        spacing: Kirigami.Units.smallSpacing

        Kirigami.Heading {
            objectName: "informationTitle"
            Layout.fillWidth: true
            level: 2
            text: i18n("Information")
            wrapMode: Text.WordWrap
        }

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("This page explains what each part of the widget does. Monitoring works without administrator rights; changes to the CPU or irqbalance use the installed helper and may ask for administrator approval.")
            wrapMode: Text.WordWrap
            opacity: 0.8
        }

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("Frequency")
            font.bold: true
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("The frequency bars show the current frequency of each CPU thread. Average and Maximum summarize the values currently being read. The bars are display-only.")
            wrapMode: Text.WordWrap
            opacity: 0.8
        }

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("CPU cores")
            font.bold: true
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("The numbered checkboxes under the bars switch individual cores on or off. CPU 0 is normally fixed online. Switching cores off can lower power use, but may also reduce performance.")
            wrapMode: Text.WordWrap
            opacity: 0.8
        }

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("Frequency limits")
            font.bold: true
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("The Minimum and Maximum sliders constrain the frequencies the CPU may use. The available range comes from the hardware. PowerDevil or a power-profile change may reset these limits.")
            wrapMode: Text.WordWrap
            opacity: 0.8
        }

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("Turbo boost")
            font.bold: true
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("Turbo boost enables or disables the processor's boost frequency when the driver exposes that control. The switch is unavailable on hardware or drivers that do not support it.")
            wrapMode: Text.WordWrap
            opacity: 0.8
        }

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("Governor")
            font.bold: true
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("The governor selects how the kernel chooses CPU frequencies, from power saving to performance. Mixed means different cores are using different governors. A Fixed frequency control appears for the userspace governor when available.")
            wrapMode: Text.WordWrap
            opacity: 0.8
        }

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("Profiles")
            font.bold: true
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("Save the current governor, limits, boost and core state as a profile in the popup. Profiles can be applied, renamed or deleted there, and assigned to AC or battery power on the Profiles settings page.")
            wrapMode: Text.WordWrap
            opacity: 0.8
        }

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("IRQ balancing")
            font.bold: true
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("When systemd or OpenRC manages irqbalance, the switch stops and disables the service so it cannot move interrupts while cores are hotplugged. Turning the switch off restores the service and its saved OpenRC runlevels. The IRQBALANCE DETECTED line appears under the core controls only while the irqbalance process is detected.")
            wrapMode: Text.WordWrap
            opacity: 0.8
        }

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("Messages and buttons")
            font.bold: true
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("A green message above the footer confirms a completed change or a reload. Errors appear under the header. The refresh icon reloads CPU data; the settings icon opens this dialog.")
            wrapMode: Text.WordWrap
            opacity: 0.8
        }

        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("Panel and permissions")
            font.bold: true
        }
        PlasmaComponents3.Label {
            Layout.fillWidth: true
            text: i18n("The General page controls the compact panel display, colours, core bars and update rate. If CPU controls are unavailable, the popup shows Enable CPU controls so the helper and policy can be installed with administrator authentication.")
            wrapMode: Text.WordWrap
            opacity: 0.8
        }

        PlasmaComponents3.Label {
            objectName: "immutableDistrosTitle"
            Layout.fillWidth: true
            text: i18n("Immutable Linux distributions")
            font.bold: true
        }

        PlasmaComponents3.Label {
            objectName: "immutableDistrosInformation"
            Layout.fillWidth: true
            text: i18n("Some distributions ship a read-only system image, for example SteamOS, Fedora Silverblue and Kinoite, openSUSE Aeon, or any OSTree-based system. The helper and the polkit action live in system directories, so they cannot be installed while the system is immutable: monitoring keeps working, but governor, limits, boost, core and irqbalance controls stay unavailable until immutability is disabled. The widget shows a warning in the popup when it detects such a system.")
            wrapMode: Text.WordWrap
            opacity: 0.8
        }

        PlasmaComponents3.Label {
            objectName: "immutableDistrosProcedure"
            Layout.fillWidth: true
            text: i18n("The procedure differs between distributions and is not performed by the widget. On a Steam Deck running SteamOS it is:")
            wrapMode: Text.WordWrap
            opacity: 0.8
        }

        PlasmaComponents3.Label {
            objectName: "immutableDistrosSteamDeckCommands"
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.gridUnit
            text: "passwd\nsudo btrfs property set -ts / ro false\nsudo pacman-key --init\nsudo pacman-key --populate archlinux\nsudo pacman-key --populate holo"
            font.family: "monospace"
            wrapMode: Text.WordWrap
        }

        PlasmaComponents3.Label {
            objectName: "immutableDistrosAfter"
            Layout.fillWidth: true
            text: i18n("Set a password for the deck user first so sudo can prompt for it. After immutability is disabled the helper can be installed; a SteamOS update restores the read-only state, so the helper has to be installed again afterwards. Check your distribution's documentation for the equivalent steps.")
            wrapMode: Text.WordWrap
            opacity: 0.8
        }

        PlasmaComponents3.Label {
            objectName: "panelSidePaddingLabel"
            Layout.fillWidth: true
            text: i18n("Dock icon side padding")
            font.bold: true
        }

        PlasmaComponents3.Label {
            objectName: "panelSidePaddingInformation"
            Layout.fillWidth: true
            text: i18n("Dock icon side padding adds equal empty space on both sides of the compact widget. It controls the compact item's width: increasing it makes the panel item wider without scaling the content. This is a manual user fix for cases where the icon text is pinched by Plasma's dock settings or there is not enough room to expand between two other widgets or icons.")
            wrapMode: Text.WordWrap
            opacity: 0.8
        }
    }
}
