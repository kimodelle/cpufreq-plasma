/*
    SPDX-FileCopyrightText: 2026 kimodelle
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick
import QtQuick.Layouts

import org.kde.kcmutils as KCM
import org.kde.kirigami as Kirigami
import org.kde.kquickcontrols as KQuickControls
import org.kde.plasma.components as PlasmaComponents3

KCM.SimpleKCM {
    id: page

    property alias cfg_showFrequency: showFrequency.checked
    property alias cfg_showUnits: showUnits.checked
    property alias cfg_showGovernor: showGovernor.checked
    property alias cfg_showLabel: showLabel.checked
    property alias cfg_labelText: labelText.text
    property alias cfg_panelSidePadding: panelSidePadding.value
    property alias cfg_useCustomColors: useCustomColors.checked
    property string cfg_colorNormal: "#eff0f1"
    property string cfg_colorWarning: "#f67400"
    property string cfg_colorCritical: "#da4453"
    property alias cfg_warningThreshold: warningThreshold.value
    property alias cfg_criticalThreshold: criticalThreshold.value
    property alias cfg_updateInterval: updateInterval.value
    property alias cfg_showScrollbar: showScrollbar.checked
    property alias cfg_showSystemLoad: showSystemLoad.checked
    property alias cfg_showCoreBars: showCoreBars.checked
    property alias cfg_showInactiveCores: showInactiveCores.checked
    property alias cfg_textResizeEnabled: textResizeEnabled.checked
    property alias cfg_textScalePercent: textScalePercent.value
    property alias cfg_animateCoreBars: animateCoreBars.checked
    property alias cfg_compactCoreBars: compactCoreBars.checked

    Kirigami.FormLayout {
        width: parent.width

        PlasmaComponents3.CheckBox {
            id: showFrequency
            Kirigami.FormData.label: i18n("Panel:")
            text: i18n("Show current frequency")
        }

        PlasmaComponents3.CheckBox {
            id: showUnits
            text: i18n("Show frequency units")
        }

        PlasmaComponents3.CheckBox {
            id: showGovernor
            text: i18n("Show current governor")
        }

        RowLayout {
            PlasmaComponents3.CheckBox {
                id: showLabel
                text: i18n("Show label")
            }

            PlasmaComponents3.TextField {
                id: labelText
                placeholderText: i18n("Label text")
                enabled: showLabel.checked
            }
        }

        Item {
            Kirigami.FormData.isSection: true
        }

        PlasmaComponents3.CheckBox {
            id: useCustomColors
            Kirigami.FormData.label: i18n("Colours:")
            text: i18n("Use custom status colours")
        }

        KQuickControls.ColorButton {
            id: normalColor
            Kirigami.FormData.label: i18n("Normal:")
            enabled: useCustomColors.checked
            color: page.cfg_colorNormal
            onColorChanged: page.cfg_colorNormal = color.toString()
        }

        KQuickControls.ColorButton {
            id: warningColor
            Kirigami.FormData.label: i18n("Warning:")
            enabled: useCustomColors.checked
            color: page.cfg_colorWarning
            onColorChanged: page.cfg_colorWarning = color.toString()
        }

        KQuickControls.ColorButton {
            id: criticalColor
            Kirigami.FormData.label: i18n("Critical:")
            enabled: useCustomColors.checked
            color: page.cfg_colorCritical
            onColorChanged: page.cfg_colorCritical = color.toString()
        }

        PlasmaComponents3.SpinBox {
            id: warningThreshold
            Kirigami.FormData.label: i18n("Warning above:")
            from: 1
            to: 100
            editable: true
        }

        PlasmaComponents3.SpinBox {
            id: criticalThreshold
            Kirigami.FormData.label: i18n("Critical above:")
            from: 1
            to: 100
            editable: true
        }

        Item {
            Kirigami.FormData.isSection: true
        }

        PlasmaComponents3.SpinBox {
            id: updateInterval
            Kirigami.FormData.label: i18n("Refresh interval (ms):")
            from: 500
            to: 10000
            stepSize: 250
            editable: true
        }

        PlasmaComponents3.CheckBox {
            id: showSystemLoad
            objectName: "showSystemLoadCheckbox"
            text: i18n("Show system load (1/5/15 min)")
        }

        PlasmaComponents3.CheckBox {
            id: showScrollbar
            objectName: "showScrollbarCheckbox"
            text: i18n("Show scrollbar")
        }

        PlasmaComponents3.CheckBox {
            id: showCoreBars
            text: i18n("Show per-core frequency bars")
        }

        PlasmaComponents3.CheckBox {
            id: showInactiveCores
            text: i18n("Show cores that are switched off")
        }

        PlasmaComponents3.CheckBox {
            id: textResizeEnabled
            text: i18n("Enable panel text resizing")
        }

        PlasmaComponents3.SpinBox {
            id: textScalePercent
            Kirigami.FormData.label: i18n("Panel text size (%):")
            from: 75
            to: 200
            stepSize: 5
            editable: true
            enabled: textResizeEnabled.checked
        }

        PlasmaComponents3.CheckBox {
            id: animateCoreBars
            text: i18n("Animate CPU core bars")
        }

        PlasmaComponents3.CheckBox {
            id: compactCoreBars
            text: i18n("Compact CPU core blocks (66% shorter)")
        }

        PlasmaComponents3.SpinBox {
            id: panelSidePadding
            objectName: "panelSidePaddingSpinBox"
            Kirigami.FormData.label: i18n("Dock icon side padding:")
            from: 0
            to: 40
            stepSize: 1
            editable: true
        }
    }
}
