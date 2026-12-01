/*
    SPDX-FileCopyrightText: 2026 kimodelle
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Window

import org.kde.kirigami as Kirigami
import org.kde.plasma.components as PlasmaComponents3
import org.kde.plasma.extras as PlasmaExtras
import org.kde.plasma.plasmoid

import "cpufreq.js" as CpuFreq

PlasmaExtras.Representation {
    id: rep

    property var state: ({})
    property var effectiveFreqs: []
    property bool applyPending: false
    property string errorMessage: ""
    property string infoMessage: ""
    property bool helperInstalled: false
    property bool helperSetupRunning: false
    property string profilesJson: ""
    property string activeProfile: ""
    property real textScale: 1.0
    property bool animateCoreBars: true
    property bool compactCoreBars: false
    property bool showSystemLoad: true
    property bool showScrollbar: true
    property var configuration: Plasmoid.configuration

    signal applyRequested(var args)
    signal profilesSaved(string json)
    signal profileActivated(string name)
    signal reloadRequested()
    signal helperInstallRequested()

    readonly property real defaultFontSize: Kirigami.Theme.defaultFont.pointSize * textScale
    readonly property real smallFontSize: Kirigami.Theme.smallFont.pointSize * textScale
    readonly property real headingFontSize: defaultFontSize * 1.2
    readonly property real availableScreenWidth: Screen.width > 0 ? Screen.width : Kirigami.Units.gridUnit * 60
    readonly property real availableScreenHeight: Screen.height > 0 ? Screen.height : Kirigami.Units.gridUnit * 40
    // Open at a comfortable but not screen-consuming width. The dialog can be
    // made narrower with Alt+Right-click-drag down to minimumPopupWidth.
    readonly property real defaultPopupWidth: Math.min(availableScreenWidth * 0.95, Kirigami.Units.gridUnit * 40)
    readonly property real minimumPopupWidth: Math.min(availableScreenWidth * 0.95, Kirigami.Units.gridUnit * 24)
    readonly property real minimumPopupHeight: Kirigami.Units.gridUnit * 14
    readonly property real contentWidthInset: rep.showScrollbar && verticalScrollBar.visible
        ? Kirigami.Units.gridUnit * 2
        : Kirigami.Units.smallSpacing * 2

    // Exposed for sizing tests; these mirror the attached Layout values.
    readonly property real popupMinimumWidth: minimumPopupWidth
    readonly property real popupPreferredWidth: defaultPopupWidth

    Layout.minimumWidth: minimumPopupWidth
    Layout.preferredWidth: defaultPopupWidth
    Layout.maximumWidth: Math.max(defaultPopupWidth + 1, availableScreenWidth * 0.95)
    Layout.preferredHeight: Kirigami.Units.gridUnit * 27
    Layout.minimumHeight: minimumPopupHeight
    Layout.maximumHeight: Math.max(minimumPopupHeight + 1, availableScreenHeight * 0.95)

    property int limitsMinValue: 0
    property int limitsMaxValue: 0

    readonly property var cores: state && state.cores ? state.cores : []
    // Keep every physical core visible. CPU0 is fixed online, and cores
    // without an online control cannot be switched from the popup.
    readonly property var displayCores: {
        const out = [];
        for (let i = 0; i < cores.length; ++i) {
            out.push({
                id: cores[i].id,
                online: cores[i].online,
                hasOnline: cores[i].hasOnline,
                max: cores[i].max
            });
        }
        return out;
    }
    readonly property var limits: state && state.limits ? state.limits : null
    readonly property var capabilities: state && state.capabilities ? state.capabilities : ({})
    readonly property var irqbalanceService: state && state.irqbalanceService ? state.irqbalanceService : ({})
    readonly property bool irqbalanceManaged: Boolean(rep.irqbalanceService.available)
    readonly property bool irqbalanceDisabled: rep.irqbalanceManaged && rep.irqbalanceService.enabled === false
    readonly property bool irqbalanceDetected: Boolean(state && state.irqbalance)
    readonly property var immutableInfo: state && state.immutable ? state.immutable : ({})
    readonly property bool immutableDetected: Boolean(rep.immutableInfo.detected)
    readonly property string governor: state && state.governor ? state.governor : ""
    readonly property var governorItems: buildGovernorItems()
    readonly property int governorIndex: buildGovernorIndex()
    readonly property var userspaceItems: CpuFreq.parseNumberList(state && state.availableFrequencies)
    readonly property bool userspaceAvailable: Boolean(rep.capabilities.userspace) && rep.userspaceItems.length > 0
    readonly property var profileList: CpuFreq.parseProfiles(profilesJson)
    readonly property var profileNames: profileList.map((profile) => profile.name)
    readonly property var statusLines: CpuFreq.statusMessages(state, configuration.warningThreshold, configuration.criticalThreshold, i18n)
    readonly property bool hasState: state && state.ok === true
    readonly property int hardwareMin: limits ? Number(limits.hardwareMin) || 0 : 0
    readonly property int hardwareMax: limits ? Number(limits.hardwareMax) || 0 : 0
    readonly property int maximumFrequency: CpuFreq.maxFrequency(effectiveFreqs)
    readonly property int averageFrequency: CpuFreq.averageFrequency(effectiveFreqs)

    function buildGovernorItems() {
        if (!state || !state.availableGovernors) {
            return [];
        }
        const items = CpuFreq.parseList(state.availableGovernors);
        return state.governorMixed ? [i18n("Mixed")].concat(items) : items;
    }

    function buildGovernorIndex() {
        if (!state || !state.availableGovernors) {
            return -1;
        }
        return state.governorMixed ? 0 : governorItems.indexOf(state.governor);
    }

    function barCores() {
        const out = [];
        for (let i = 0; i < cores.length; ++i) {
            if (!rep.configuration.showInactiveCores && !cores[i].online) {
                continue;
            }
            // Keep the model stable across frequency updates; the delegate reads
            // the live value so the Repeater does not rebuild every core on each
            // sensor tick.
            out.push({
                id: cores[i].id,
                online: cores[i].online,
                maximum: Number(cores[i].max) || hardwareMax
            });
        }
        return out;
    }

    function syncLimits() {
        if (!limits) {
            return;
        }
        if (minSlider.pressed || maxSlider.pressed) {
            return;
        }
        rep.limitsMinValue = Number(limits.min) || 0;
        rep.limitsMaxValue = Number(limits.max) || 0;
    }

    function commitLimits() {
        const args = [];
        if (rep.limitsMinValue > 0) {
            args.push("--frequency-min=" + Math.round(rep.limitsMinValue));
        }
        if (rep.limitsMaxValue > 0) {
            args.push("--frequency-max=" + Math.round(rep.limitsMaxValue));
        }
        if (args.length > 0) {
            rep.applyRequested(args);
        }
    }

    function commitGovernor(item) {
        if (!item || item === i18n("Mixed") || item === rep.governor) {
            return;
        }
        const name = String(item).replace(/[^a-z0-9_]/gi, "");
        if (name !== "") {
            rep.applyRequested(["--governor=" + name]);
        }
    }

    function commitBoost(enabled) {
        rep.applyRequested(["--boost=" + (enabled ? "1" : "0")]);
    }

    function commitIrqbalance(disabled) {
        rep.applyRequested(["--irqbalance=" + (disabled ? "disable" : "enable")]);
    }

    function commitCore(core, enabled) {
        rep.applyRequested(["--core=" + Number(core.id) + ":" + (enabled ? "on" : "off")]);
    }

    function commitUserspace(frequency) {
        if (Number(frequency) > 0) {
            rep.applyRequested(["--userspace=" + Math.round(Number(frequency))]);
        }
    }

    function applyNamedProfile(name) {
        const profile = CpuFreq.findProfile(rep.profileList, name);
        if (!profile) {
            return;
        }
        const args = CpuFreq.buildApplyArguments(profile, rep.state);
        rep.profileActivated(profile.name);
        if (args.length > 0) {
            rep.applyRequested(args);
        }
    }

    function saveCurrentProfile(name) {
        const trimmed = String(name || "").trim();
        if (trimmed === "" || !rep.hasState) {
            return;
        }
        const profile = CpuFreq.profileFromState(trimmed, rep.state);
        rep.profilesSaved(CpuFreq.serializeProfiles(CpuFreq.upsertProfile(rep.profileList, profile)));
        rep.profileActivated(trimmed);
        profileNameField.text = "";
    }

    function renameProfile(from, to) {
        const trimmed = String(to || "").trim();
        if (!from || trimmed === "" || from === trimmed) {
            return;
        }
        const profile = CpuFreq.findProfile(rep.profileList, from);
        if (!profile) {
            return;
        }
        const renamed = CpuFreq.profileFromState(trimmed, rep.state);
        renamed.governor = profile.governor || "";
        renamed.boost = profile.boost;
        renamed.minFreq = profile.minFreq;
        renamed.maxFreq = profile.maxFreq;
        renamed.coresOnline = profile.coresOnline;
        const without = CpuFreq.removeProfile(rep.profileList, from);
        rep.profilesSaved(CpuFreq.serializeProfiles(CpuFreq.upsertProfile(without, renamed)));
        if (rep.activeProfile === from) {
            rep.profileActivated(trimmed);
        }
        profileNameField.text = "";
    }

    function deleteProfile(name) {
        if (!name) {
            return;
        }
        rep.profilesSaved(CpuFreq.serializeProfiles(CpuFreq.removeProfile(rep.profileList, name)));
        if (rep.activeProfile === name) {
            rep.profileActivated("");
        }
    }

    Connections {
        target: rep
        function onStateChanged() {
            rep.syncLimits();
        }
    }

    Component.onCompleted: syncLimits()

    contentItem: Item {
        anchors.fill: parent

        ColumnLayout {
            objectName: "popupColumnLayout"
            width: parent.width
            height: parent.height
            spacing: 0

        Flickable {
            id: flickable
            objectName: "popupFlickable"
            Layout.fillWidth: true
            Layout.fillHeight: true
            clip: true
            contentWidth: Math.max(width, contentColumn.width)
            contentHeight: contentColumn.implicitHeight + Kirigami.Units.smallSpacing * 2
            boundsBehavior: Flickable.StopAtBounds
            QQC2.ScrollBar.vertical: QQC2.ScrollBar {
                id: verticalScrollBar
                objectName: "popupScrollBar"
                policy: rep.showScrollbar ? QQC2.ScrollBar.AsNeeded : QQC2.ScrollBar.AlwaysOff
            }

            ColumnLayout {
                id: contentColumn
                objectName: "popupContentColumn"
                width: Math.max(0, flickable.width - rep.contentWidthInset)
                x: Kirigami.Units.smallSpacing
                y: Kirigami.Units.smallSpacing
                spacing: Kirigami.Units.smallSpacing

                // ---------------------------------------------------------
                // Header
                // ---------------------------------------------------------
                RowLayout {
                    Layout.fillWidth: true
                    spacing: Kirigami.Units.smallSpacing

                    Kirigami.Icon {
                        source: "cpu"
                        implicitWidth: Kirigami.Units.iconSizes.medium
                        implicitHeight: Kirigami.Units.iconSizes.medium
                    }

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        PlasmaComponents3.Label {
                            Layout.fillWidth: true
                            text: rep.state.model ? rep.state.model : i18n("CPU Frequency")
                            font.bold: true
                            font.pointSize: rep.defaultFontSize
                            elide: Text.ElideRight
                        }

                        PlasmaComponents3.Label {
                            Layout.fillWidth: true
                            text: rep.hasState
                                ? i18n("%1 • kernel %2", rep.state.driver, rep.state.kernel)
                                : i18n("Reading CPU information…")
                            opacity: 0.7
                            font.pointSize: rep.smallFontSize
                            elide: Text.ElideRight
                        }
                    }

                    PlasmaComponents3.Label {
                        objectName: "systemLoadLabel"
                        Layout.rightMargin: Kirigami.Units.gridUnit
                        visible: rep.hasState && rep.showSystemLoad
                        text: i18n("Load %1", CpuFreq.loadAverages(rep.state))
                        opacity: 0.8
                        font.pointSize: rep.defaultFontSize
                    }
                }

                Kirigami.InlineMessage {
                    Layout.fillWidth: true
                    visible: rep.errorMessage !== ""
                    type: Kirigami.MessageType.Error
                    text: rep.errorMessage
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    spacing: 0
                    visible: rep.statusLines.length > 0
                    Repeater {
                        model: rep.statusLines
                        delegate: PlasmaComponents3.Label {
                            required property var modelData
                            Layout.fillWidth: true
                            text: "• " + modelData
                            opacity: 0.8
                            font.pointSize: rep.smallFontSize
                            wrapMode: Text.WordWrap
                        }
                    }
                }

                // Optional service control for the IRQ affinity race that can
                // disturb core hotplug. It is only shown when systemd or OpenRC
                // reports a manageable irqbalance service.
                RowLayout {
                    objectName: "irqbalanceRow"
                    Layout.fillWidth: true
                    visible: rep.hasState && rep.irqbalanceManaged
                    spacing: Kirigami.Units.smallSpacing

                    ColumnLayout {
                        Layout.fillWidth: true
                        spacing: 0

                        PlasmaComponents3.Label {
                            text: i18n("IRQ balancing")
                            font.bold: true
                            font.pointSize: rep.defaultFontSize
                        }

                        PlasmaComponents3.Label {
                            Layout.fillWidth: true
                            text: i18n("Stops and disables the irqbalance service so it cannot move IRQs while cores are hotplugged.")
                            opacity: 0.7
                            font.pointSize: rep.smallFontSize
                            wrapMode: Text.WordWrap
                        }
                    }

                    PlasmaComponents3.Switch {
                        id: irqbalanceSwitch
                        objectName: "irqbalanceSwitch"
                        text: i18n("Disable irqbalance")
                        Accessible.name: i18n("Disable irqbalance")
                        checked: rep.irqbalanceDisabled
                        enabled: rep.helperInstalled && !rep.applyPending
                        onToggled: rep.commitIrqbalance(checked)
                    }
                }

                Kirigami.Separator {
                    objectName: "sectionDivider"
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.smallSpacing
                    Layout.bottomMargin: Kirigami.Units.smallSpacing
                    weight: Kirigami.Separator.Weight.Light
                    visible: rep.hasState && rep.configuration.showCoreBars
                }

                // ---------------------------------------------------------
                // Frequency monitor
                // ---------------------------------------------------------
                PlasmaExtras.Heading {
                    Layout.fillWidth: true
                    level: 4
                    text: i18n("Frequency")
                    font.pointSize: rep.headingFontSize
                    visible: rep.hasState && rep.configuration.showCoreBars
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: rep.hasState && rep.configuration.showCoreBars
                    PlasmaComponents3.Label {
                        text: i18n("Average %1", CpuFreq.formatFreq(rep.averageFrequency, true))
                        font.pointSize: rep.defaultFontSize
                    }
                    Item { Layout.fillWidth: true }
                    PlasmaComponents3.Label {
                        Layout.rightMargin: Kirigami.Units.gridUnit
                        text: i18n("Maximum %1", CpuFreq.formatFreq(rep.maximumFrequency, true))
                        font.bold: true
                        font.pointSize: rep.defaultFontSize
                    }
                }

                Grid {
                    id: coreGrid
                    objectName: "coreGrid"
                    Layout.fillWidth: true
                    visible: rep.hasState && rep.configuration.showCoreBars
                    columns: Math.max(2, Math.floor(width / (Kirigami.Units.gridUnit * 3.6)))
                    spacing: Kirigami.Units.smallSpacing

                    Repeater {
                        model: rep.barCores()
                        delegate: CoreBar {
                            required property var modelData
                            width: (coreGrid.width - coreGrid.spacing * (coreGrid.columns - 1)) / coreGrid.columns
                            coreIndex: modelData.id
                            frequency: Number(rep.effectiveFreqs[modelData.id]) || 0
                            maximum: modelData.maximum
                            limitMaximum: rep.limits ? Number(rep.limits.max) || 0 : 0
                            online: modelData.online
                            compact: true
                            dense: rep.compactCoreBars
                            animate: rep.animateCoreBars
                            textScale: rep.textScale
                        }
                    }
                }

                PlasmaExtras.Heading {
                    objectName: "cpuCoresHeading"
                    Layout.fillWidth: true
                    level: 4
                    text: i18n("CPU cores")
                    font.pointSize: rep.headingFontSize
                    visible: rep.hasState && rep.capabilities.cores
                }

                Flow {
                    objectName: "coreToggleFlow"
                    Layout.fillWidth: true
                    visible: rep.hasState && rep.capabilities.cores
                    spacing: Kirigami.Units.smallSpacing

                    Repeater {
                        model: rep.displayCores
                        delegate: PlasmaComponents3.CheckBox {
                            required property var modelData
                            objectName: "coreSwitch"
                            text: String(modelData.id)
                            checked: Boolean(modelData.online)
                            enabled: Number(modelData.id) !== 0 && Boolean(modelData.hasOnline)
                                && rep.helperInstalled && !rep.applyPending
                            font.pointSize: rep.defaultFontSize
                            onToggled: rep.commitCore(modelData, checked)
                        }
                    }
                }

                PlasmaComponents3.Label {
                    objectName: "irqbalanceDetectedLabel"
                    Layout.fillWidth: true
                    visible: rep.hasState && rep.capabilities.cores && rep.irqbalanceDetected
                    text: i18n("IRQBALANCE DETECTED. READ INFORMATION IN THE SETTINGS AREA")
                    opacity: 0.7
                    font.pointSize: rep.smallFontSize
                    wrapMode: Text.WordWrap
                }

                Kirigami.Separator {
                    objectName: "sectionDivider"
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.smallSpacing
                    Layout.bottomMargin: Kirigami.Units.smallSpacing
                    weight: Kirigami.Separator.Weight.Light
                    visible: rep.hasState && rep.capabilities.limits
                }

                // ---------------------------------------------------------
                // Frequency limits
                // ---------------------------------------------------------
                PlasmaExtras.Heading {
                    objectName: "limitsHeading"
                    Layout.fillWidth: true
                    level: 4
                    text: i18n("Frequency limits")
                    font.pointSize: rep.headingFontSize
                    visible: rep.hasState && rep.capabilities.limits
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: rep.hasState && rep.capabilities.limits
                    spacing: Kirigami.Units.smallSpacing

                    RowLayout {
                        Layout.fillWidth: true
                        PlasmaComponents3.Label {
                            text: i18n("Minimum")
                            font.pointSize: rep.defaultFontSize
                        }
                        Item { Layout.fillWidth: true }
                        PlasmaComponents3.Label {
                            Layout.rightMargin: Kirigami.Units.gridUnit
                            text: CpuFreq.formatFreq(rep.limitsMinValue, true)
                            font.bold: true
                        }
                    }

                    PlasmaComponents3.Slider {
                        id: minSlider
                        objectName: "minSlider"
                        Layout.fillWidth: true
                        from: rep.hardwareMin
                        to: rep.limitsMaxValue > 0 ? rep.limitsMaxValue : rep.hardwareMax
                        stepSize: 100000
                        snapMode: QQC2.Slider.SnapAlways
                        value: rep.limitsMinValue
                        enabled: rep.helperInstalled && !rep.applyPending
                        onMoved: {
                            rep.limitsMinValue = value;
                            if (rep.limitsMaxValue < rep.limitsMinValue) {
                                rep.limitsMaxValue = rep.limitsMinValue;
                            }
                        }
                        onPressedChanged: {
                            if (!pressed) {
                                rep.commitLimits();
                            }
                        }
                    }

                    RowLayout {
                        Layout.fillWidth: true
                        PlasmaComponents3.Label {
                            text: i18n("Maximum")
                            font.pointSize: rep.defaultFontSize
                        }
                        Item { Layout.fillWidth: true }
                        PlasmaComponents3.Label {
                            Layout.rightMargin: Kirigami.Units.gridUnit
                            text: CpuFreq.formatFreq(rep.limitsMaxValue, true)
                            font.bold: true
                        }
                    }

                    PlasmaComponents3.Slider {
                        id: maxSlider
                        objectName: "maxSlider"
                        Layout.fillWidth: true
                        from: rep.limitsMinValue > 0 ? rep.limitsMinValue : rep.hardwareMin
                        to: rep.hardwareMax
                        stepSize: 100000
                        snapMode: QQC2.Slider.SnapAlways
                        value: rep.limitsMaxValue
                        enabled: rep.helperInstalled && !rep.applyPending
                        onMoved: {
                            rep.limitsMaxValue = value;
                            if (rep.limitsMinValue > rep.limitsMaxValue) {
                                rep.limitsMinValue = rep.limitsMaxValue;
                            }
                        }
                        onPressedChanged: {
                            if (!pressed) {
                                rep.commitLimits();
                            }
                        }
                    }
                }

                // ---------------------------------------------------------
                // Turbo boost
                // ---------------------------------------------------------
                RowLayout {
                    objectName: "turboRow"
                    Layout.fillWidth: true
                    visible: rep.hasState && rep.capabilities.boost

                    Item { Layout.fillWidth: true }

                    PlasmaComponents3.Switch {
                        id: boostSwitch
                        objectName: "boostSwitch"
                        text: i18n("Turbo boost")
                        Accessible.name: i18n("Turbo boost")
                        checked: rep.state.boost ? Boolean(rep.state.boost.enabled) : false
                        enabled: rep.helperInstalled && !rep.applyPending
                        onToggled: rep.commitBoost(checked)
                    }
                }

                Kirigami.Separator {
                    objectName: "sectionDivider"
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.smallSpacing
                    Layout.bottomMargin: Kirigami.Units.smallSpacing
                    weight: Kirigami.Separator.Weight.Light
                    visible: rep.hasState && rep.capabilities.governor
                }

                // ---------------------------------------------------------
                // Governor
                // ---------------------------------------------------------
                PlasmaExtras.Heading {
                    objectName: "governorHeading"
                    Layout.fillWidth: true
                    level: 4
                    text: i18n("Governor")
                    font.pointSize: rep.headingFontSize
                    visible: rep.hasState && rep.capabilities.governor
                }

                RowLayout {
                    Layout.fillWidth: true
                    visible: rep.hasState && rep.capabilities.governor

                    PlasmaComponents3.ComboBox {
                        id: governorCombo
                        objectName: "governorCombo"
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                        implicitWidth: Math.max(Kirigami.Units.gridUnit * 12, rep.defaultFontSize * 10)
                        implicitHeight: Math.max(Kirigami.Units.gridUnit * 2.2, rep.defaultFontSize * 2.6)
                        font.pointSize: rep.defaultFontSize
                        model: rep.governorItems
                        currentIndex: rep.governorIndex
                        enabled: rep.helperInstalled && !rep.applyPending
                        onActivated: (index) => rep.commitGovernor(rep.governorItems[index])
                    }

                    PlasmaComponents3.Label {
                        visible: rep.hasState && Boolean(rep.state.governorMixed)
                        text: i18n("mixed")
                        opacity: 0.7
                        font.pointSize: rep.defaultFontSize
                    }
                }

                RowLayout {
                    objectName: "userspaceRow"
                    Layout.fillWidth: true
                    visible: rep.hasState && rep.userspaceAvailable && rep.governor === "userspace"

                    PlasmaComponents3.Label {
                        text: i18n("Fixed frequency")
                        font.pointSize: rep.defaultFontSize
                    }

                    PlasmaComponents3.ComboBox {
                        id: userspaceCombo
                        objectName: "userspaceCombo"
                        Layout.preferredWidth: Kirigami.Units.gridUnit * 12
                        implicitWidth: Math.max(Kirigami.Units.gridUnit * 12, rep.defaultFontSize * 10)
                        implicitHeight: Math.max(Kirigami.Units.gridUnit * 2.2, rep.defaultFontSize * 2.6)
                        font.pointSize: rep.defaultFontSize
                        model: rep.userspaceItems.map((frequency) => CpuFreq.formatFreq(frequency, true))
                        currentIndex: -1
                        enabled: rep.helperInstalled && !rep.applyPending
                        onActivated: (index) => rep.commitUserspace(rep.userspaceItems[index])
                    }
                }

                Kirigami.Separator {
                    objectName: "sectionDivider"
                    Layout.fillWidth: true
                    Layout.topMargin: Kirigami.Units.smallSpacing
                    Layout.bottomMargin: Kirigami.Units.smallSpacing
                    weight: Kirigami.Separator.Weight.Light
                    visible: rep.hasState
                }

                // ---------------------------------------------------------
                // Profiles
                // ---------------------------------------------------------
                PlasmaExtras.Heading {
                    Layout.fillWidth: true
                    level: 4
                    text: i18n("Profiles")
                    font.pointSize: rep.headingFontSize
                    visible: rep.hasState
                }

                ColumnLayout {
                    Layout.fillWidth: true
                    visible: rep.hasState
                    spacing: Kirigami.Units.smallSpacing

                    RowLayout {
                        Layout.fillWidth: true

                        PlasmaComponents3.ComboBox {
                            id: profileCombo
                            Layout.preferredWidth: Kirigami.Units.gridUnit * 10
                            implicitWidth: Math.max(Kirigami.Units.gridUnit * 10, rep.defaultFontSize * 9)
                            implicitHeight: Math.max(Kirigami.Units.gridUnit * 2.2, rep.defaultFontSize * 2.6)
                            font.pointSize: rep.defaultFontSize
                            model: rep.profileNames
                            currentIndex: Math.max(-1, rep.profileList.findIndex((profile) => profile.name === rep.activeProfile))
                            enabled: rep.profileList.length > 0
                            onActivated: (index) => profileCombo.currentIndex = index
                        }

                        PlasmaComponents3.Button {
                            text: i18n("Apply")
                            font.pointSize: rep.defaultFontSize
                            enabled: profileCombo.currentIndex >= 0 && rep.helperInstalled && !rep.applyPending
                            onClicked: rep.applyNamedProfile(rep.profileList[profileCombo.currentIndex].name)
                        }

                        PlasmaComponents3.Button {
                            text: i18n("Delete")
                            font.pointSize: rep.defaultFontSize
                            enabled: profileCombo.currentIndex >= 0
                            onClicked: {
                                const name = rep.profileList[profileCombo.currentIndex].name;
                                rep.deleteProfile(name);
                                profileCombo.currentIndex = -1;
                            }
                        }
                    }

                    PlasmaComponents3.Label {
                        Layout.fillWidth: true
                        visible: profileCombo.currentIndex >= 0
                        text: CpuFreq.profileSummary(rep.profileList[profileCombo.currentIndex])
                        opacity: 0.7
                        font.pointSize: rep.smallFontSize
                        wrapMode: Text.WordWrap
                    }

                    RowLayout {
                        Layout.fillWidth: true

                        PlasmaComponents3.TextField {
                            id: profileNameField
                            Layout.fillWidth: true
                            placeholderText: i18n("Profile name")
                            font.pointSize: rep.defaultFontSize
                        }

                        PlasmaComponents3.Button {
                            text: i18n("Save current")
                            font.pointSize: rep.defaultFontSize
                            enabled: profileNameField.text.trim() !== "" && !rep.applyPending
                            onClicked: rep.saveCurrentProfile(profileNameField.text)
                        }

                        PlasmaComponents3.Button {
                            text: i18n("Rename")
                            font.pointSize: rep.defaultFontSize
                            enabled: profileCombo.currentIndex >= 0 && profileNameField.text.trim() !== ""
                            onClicked: rep.renameProfile(rep.profileList[profileCombo.currentIndex].name, profileNameField.text)
                        }
                    }

                }

                // ---------------------------------------------------------
                // Information
                // ---------------------------------------------------------
                PlasmaComponents3.Label {
                    Layout.fillWidth: true
                    visible: rep.hasState
                    text: i18n("PowerDevil may reset governor and limits when the power profile changes.")
                    opacity: 0.6
                    font.pointSize: rep.smallFontSize
                    wrapMode: Text.WordWrap
                }
            }
        }

        Kirigami.InlineMessage {
            objectName: "immutableDistroBanner"
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            Layout.rightMargin: rep.contentWidthInset
            visible: rep.immutableDetected
            type: Kirigami.MessageType.Warning
            text: i18n("This system is immutable: its system files are read-only. Most CPU controls need the installed helper, which cannot be stored there until immutability is disabled for your distribution. See Information in the settings for the Steam Deck example.")
        }

        RowLayout {
            objectName: "monitoringOnlyBanner"
            visible: !rep.helperInstalled
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing

            PlasmaComponents3.Label {
                objectName: "monitoringOnlyLabel"
                Layout.fillWidth: true
                text: rep.immutableDetected
                    ? i18n("CPU controls cannot be installed while this system is immutable. Turn off immutability first; see Information in the settings for the Steam Deck example.")
                    : i18n("Monitoring only. Administrator changes need a one-time system setup.")
                opacity: 0.8
                font.pointSize: rep.smallFontSize
                wrapMode: Text.WordWrap
            }

            PlasmaComponents3.Button {
                objectName: "enableControlsButton"
                text: rep.helperSetupRunning
                    ? i18n("Enabling…")
                    : i18n("Enable CPU controls…")
                Accessible.name: i18n("Enable CPU controls")
                icon.name: "lock"
                font.pointSize: rep.smallFontSize
                enabled: !rep.helperSetupRunning && !rep.applyPending && !rep.immutableDetected
                onClicked: rep.helperInstallRequested()
            }
        }

        Kirigami.InlineMessage {
            objectName: "infoMessage"
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            Layout.rightMargin: rep.contentWidthInset
            visible: rep.infoMessage !== ""
            type: Kirigami.MessageType.Positive
            text: rep.infoMessage
        }

        RowLayout {
            objectName: "footerRow"
            Layout.fillWidth: true
            Layout.margins: Kirigami.Units.smallSpacing
            Layout.rightMargin: rep.contentWidthInset

            PlasmaComponents3.Label {
                objectName: "approvalHintLabel"
                visible: !rep.helperInstalled
                text: i18n("Monitoring only")
                opacity: 0.7
                font.pointSize: rep.smallFontSize
                elide: Text.ElideRight
            }

            Item { Layout.fillWidth: true }

            PlasmaComponents3.ToolButton {
                objectName: "reloadWidgetButton"
                Accessible.name: i18n("Reload data")
                icon.name: "view-refresh"
                enabled: !rep.applyPending
                onClicked: rep.reloadRequested()

                PlasmaComponents3.ToolTip {
                    text: i18n("Reload data")
                }
            }

            PlasmaComponents3.ToolButton {
                objectName: "configureButton"
                icon.name: "configure"
                Accessible.name: i18n("Settings")
                onClicked: Plasmoid.internalAction("configure").trigger()

                PlasmaComponents3.ToolTip {
                    text: i18n("Settings")
                }
            }
        }

    }
}

}
