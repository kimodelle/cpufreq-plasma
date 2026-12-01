/*
    SPDX-FileCopyrightText: 2026 kimodelle
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick
import QtQuick.Layouts

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.plasmoid

import "cpufreq.js" as CpuFreq

Item {
    id: compact

    property var state: ({})
    property var effectiveFreqs: []
    property int statusLevel: 0
    property real textScale: 1.0
    property var configuration: Plasmoid.configuration

    signal clicked()

    readonly property bool showFrequency: configuration.showFrequency
    readonly property bool showUnits: configuration.showUnits
    readonly property bool showGovernor: configuration.showGovernor
    readonly property bool showLabel: configuration.showLabel
    readonly property bool labelVisible: showLabel && labelText !== ""
    readonly property bool showFallbackIcon: !showFrequency && !labelVisible
    readonly property bool darkTheme: Kirigami.Theme.textColor.hsvValue > 0.5
    readonly property url fallbackCpuIconSource: compact.darkTheme
        ? Qt.resolvedUrl("../icons/cpu-darkmode.svg")
        : Qt.resolvedUrl("../icons/cpu-lightmode.svg")
    readonly property string labelText: configuration.labelText
    readonly property string governorText: {
        if (!state.governor) {
            return "";
        }
        return state.governor === "mixed" ? i18n("mixed") : state.governor;
    }
    readonly property string frequencyText: CpuFreq.formatFreq(CpuFreq.maxFrequency(effectiveFreqs), showUnits)
    readonly property color statusColor: {
        if (!configuration.useCustomColors) {
            return Kirigami.Theme.textColor;
        }
        if (statusLevel >= 2) {
            return configuration.colorCritical;
        }
        if (statusLevel === 1) {
            return configuration.colorWarning;
        }
        return configuration.colorNormal;
    }

    readonly property int panelHorizontalPadding: CpuFreq.effectivePanelSidePadding(configuration)
    readonly property int contentWidth: Math.ceil(layout.implicitWidth)
    readonly property int autoCompactWidth: contentWidth + panelHorizontalPadding * 2

    implicitWidth: autoCompactWidth
    implicitHeight: layout.implicitHeight + Kirigami.Units.smallSpacing
    Layout.preferredWidth: autoCompactWidth
    Layout.minimumWidth: autoCompactWidth
    Layout.maximumWidth: autoCompactWidth

    RowLayout {
        id: layout
        objectName: "compactLayout"
        anchors.centerIn: parent
        spacing: Kirigami.Units.smallSpacing

        Kirigami.Icon {
            objectName: "fallbackCpuIcon"
            visible: compact.showFallbackIcon
            source: compact.fallbackCpuIconSource
            implicitWidth: Kirigami.Units.iconSizes.small
            implicitHeight: implicitWidth
        }

        PlasmaComponents3.Label {
            objectName: "frequencyLabel"
            visible: compact.showFrequency
            text: compact.frequencyText
            color: compact.statusColor
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * compact.textScale
        }

        PlasmaComponents3.Label {
            objectName: "governorLabel"
            visible: compact.showGovernor && compact.governorText !== ""
            text: compact.governorText
            color: compact.statusColor
            opacity: 0.75
            font.pointSize: Kirigami.Theme.smallFont.pointSize * compact.textScale
        }

        PlasmaComponents3.Label {
            objectName: "customLabel"
            visible: compact.labelVisible
            text: compact.labelText
            color: compact.statusColor
            font.pointSize: Kirigami.Theme.defaultFont.pointSize * compact.textScale
            // Compensate the label's right side-bearing so a label-only widget
            // does not leave one transparent pixel inside the configured gutter.
            Layout.rightMargin: compact.statusLevel > 0 ? 0 : -1
        }

        Rectangle {
            objectName: "statusDot"
            visible: compact.statusLevel > 0
            implicitWidth: Kirigami.Units.smallSpacing * 1.3
            implicitHeight: implicitWidth
            radius: width / 2
            color: compact.statusColor
        }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.LeftButton
        onClicked: compact.clicked()
    }
}
