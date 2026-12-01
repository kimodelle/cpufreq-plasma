import QtQuick
import QtQuick.Controls as QQC2
import org.kde.kirigami as Kirigami

Item {
    id: harness
    width: 1000
    height: 700
    property var fullComponent: null
    property var full: null
    property int failures: 0
    property var results: []
    property bool reloadSignaled: false
    property bool helperInstallSignaled: false
    property var applyCalls: []
    property var profilesSavedCalls: []
    property string profileActivatedName: ""

    Connections {
        target: full
        function onReloadRequested() {
            harness.reloadSignaled = true
        }
        function onHelperInstallRequested() {
            harness.helperInstallSignaled = true
        }
        function onApplyRequested(args) {
            harness.applyCalls.push(args)
        }
        function onProfilesSaved(json) {
            harness.profilesSavedCalls.push(json)
        }
        function onProfileActivated(name) {
            harness.profileActivatedName = name
        }
    }

    function findByName(node, name) {
        if (!node) return null;
        if (node.objectName === name) return node;
        const kids = node.children || [];
        for (let i = 0; i < kids.length; ++i) {
            const found = findByName(kids[i], name);
            if (found) return found;
        }
        return null;
    }

    function countByName(node, name) {
        if (!node) return 0;
        let count = node.objectName === name ? 1 : 0;
        const kids = node.children || [];
        for (let i = 0; i < kids.length; ++i) {
            count += countByName(kids[i], name);
        }
        return count;
    }

    function check(name, actual, expected) {
        const ok = String(actual) === String(expected);
        if (!ok) failures += 1;
        results.push((ok ? "PASS " : "FAIL ") + name + " actual=" + actual + " expected=" + expected);
    }

    function mockConfig() {
        return {
            showInactiveCores: true,
            showCoreBars: true,
            warningThreshold: 70,
            criticalThreshold: 90
        };
    }

    function mockState() {
        const args = Qt.application.arguments;
        const live = args.length >= 3 ? args.slice(-3) : ["0.42", "0.35", "0.28"];
        return {
            ok: true,
            model: "Test CPU",
            driver: "intel_pstate",
            kernel: "6.12",
            coreCount: 4,
            governor: "performance",
            governorMixed: false,
            irqbalance: true,
            irqbalanceService: { available: true, enabled: true, running: true, state: "enabled" },
            capabilities: { governor: true, limits: true, boost: true, cores: true, userspace: false },
            limits: { min: 800000, max: 3500000, hardwareMin: 800000, hardwareMax: 3500000 },
            boost: { supported: true, enabled: true },
            load: { percent: 42, loadavg: live[0], load1: live[0], load5: live[1], load15: live[2] },
            cores: [
                { id: 0, online: true, max: 3500000, freq: 1200000, hasOnline: false },
                { id: 1, online: true, max: 3500000, freq: 1800000, hasOnline: true },
                { id: 2, online: true, max: 3500000, freq: 2400000, hasOnline: true },
                { id: 3, online: false, max: 3500000, freq: 0, hasOnline: true }
            ],
            availableGovernors: "performance powersave",
            availableFrequencies: "800000 1200000 1800000"
        };
    }

    Component.onCompleted: {
        fullComponent = Qt.createComponent("../../contents/ui/FullRepresentation.qml");
        if (!fullComponent || fullComponent.status !== Component.Ready) {
            console.log("HARNESS_ERROR=" + (fullComponent ? fullComponent.errorString() : "component-null"));
            Qt.exit(1);
            return;
        }
        full = fullComponent.createObject(harness, {
            width: 1000,
            height: 700,
            configuration: mockConfig(),
            state: mockState(),
            effectiveFreqs: [1200000, 1800000, 2400000, 0],
            showScrollbar: true,
            showSystemLoad: true,
            helperInstalled: true,
            profilesJson: "[]"
        });
        if (!full) {
            console.log("HARNESS_ERROR=createObject-null");
            Qt.exit(1);
            return;
        }
        Qt.callLater(runChecks);
    }

    function runChecks() {
        const flickable = findByName(full, "popupFlickable");
        const column = findByName(full, "popupContentColumn");
        const scrollbar = findByName(full, "popupScrollBar");
        const loadLabel = findByName(full, "systemLoadLabel");
        const reloadButton = findByName(full, "reloadWidgetButton");
        const configureButton = findByName(full, "configureButton");
        const footerRow = findByName(full, "footerRow");
        const infoMessage = findByName(full, "infoMessage");
        const contentLayout = findByName(full, "popupColumnLayout");
        const approvalHint = findByName(full, "approvalHintLabel");
        const monitoringBanner = findByName(full, "monitoringOnlyBanner");
        const monitoringLabel = findByName(full, "monitoringOnlyLabel");
        const immutableBanner = findByName(full, "immutableDistroBanner");
        const enableControls = findByName(full, "enableControlsButton");
        const governorCombo = findByName(full, "governorCombo");
        const minSlider = findByName(full, "minSlider");
        const maxSlider = findByName(full, "maxSlider");
        const boostSwitch = findByName(full, "boostSwitch");
        const irqbalanceSwitch = findByName(full, "irqbalanceSwitch");
        const irqbalanceDetectedLabel = findByName(full, "irqbalanceDetectedLabel");
        const userspaceRow = findByName(full, "userspaceRow");
        const coreGrid = findByName(full, "coreGrid");
        const cpuCoresHeading = findByName(full, "cpuCoresHeading");
        const coreToggleFlow = findByName(full, "coreToggleFlow");
        const limitsHeading = findByName(full, "limitsHeading");
        const governorHeading = findByName(full, "governorHeading");
        const turboRow = findByName(full, "turboRow");
        check("widgets.flickable", flickable !== null, true);
        check("widgets.column", column !== null, true);
        check("widgets.scrollbar", scrollbar !== null, true);
        check("widgets.loadLabel", loadLabel !== null, true);
        check("widgets.reloadButton", reloadButton !== null, true);
        check("widgets.configureButton", configureButton !== null, true);
        check("widgets.footerRow", footerRow !== null, true);
        check("widgets.infoMessage", infoMessage !== null, true);
        check("widgets.noRestartHint", findByName(full, "qmlRestartHint") === null, true);
        check("widgets.contentLayout", contentLayout !== null, true);
        check("widgets.monitoringBanner", monitoringBanner !== null, true);
        check("widgets.monitoringLabel", monitoringLabel !== null, true);
        check("widgets.immutableBanner", immutableBanner !== null, true);
        check("widgets.enableControls", enableControls !== null, true);
        check("widgets.governorControl", governorCombo !== null, true);
        check("widgets.minControl", minSlider !== null, true);
        check("widgets.maxControl", maxSlider !== null, true);
        check("widgets.boostControl", boostSwitch !== null, true);
        if (boostSwitch) {
            check("controls.boostAccessibleName", boostSwitch.Accessible.name, "Turbo boost");
            check("controls.boostVisibleLabel", boostSwitch.text, "Turbo boost");
        }
        check("widgets.irqbalanceControl", irqbalanceSwitch !== null, true);
        check("widgets.irqbalanceDetectedLabel", irqbalanceDetectedLabel !== null, true);
        if (irqbalanceDetectedLabel) {
            check("irqbalance.detectedLabelText", irqbalanceDetectedLabel.text,
                  "IRQBALANCE DETECTED. READ INFORMATION IN THE SETTINGS AREA");
            check("irqbalance.detectedLabelVisible", irqbalanceDetectedLabel.visible, true);
        }
        if (irqbalanceSwitch) {
            check("controls.irqbalanceText", irqbalanceSwitch.text, "Disable irqbalance");
            check("controls.irqbalanceAccessibleName", irqbalanceSwitch.Accessible.name, "Disable irqbalance");
            check("controls.irqbalanceCheckedEnabled", irqbalanceSwitch.checked, false);
            check("controls.irqbalanceEnabled", irqbalanceSwitch.enabled, true);
        }
        check("widgets.userspaceRow", userspaceRow !== null, true);
        check("sections.dividerCount", countByName(full, "sectionDivider"), 4);
        check("widgets.coreGrid", coreGrid !== null, true);
        check("widgets.cpuCoresHeading", cpuCoresHeading !== null, true);
        check("widgets.coreToggleFlow", coreToggleFlow !== null, true);
        if (coreGrid && cpuCoresHeading && coreToggleFlow) {
            check("cores.togglesBelowBars", coreGrid.y < cpuCoresHeading.y, true);
            check("cores.headingAboveToggles", cpuCoresHeading.y < coreToggleFlow.y, true);
        }
        check("widgets.limitsHeading", limitsHeading !== null, true);
        check("widgets.governorHeading", governorHeading !== null, true);
        if (limitsHeading && governorHeading) {
            check("sections.governorBelowLimits", limitsHeading.y < governorHeading.y, true);
        }
        check("widgets.turboRow", turboRow !== null, true);
        if (limitsHeading && turboRow && governorHeading) {
            check("sections.turboAboveGovernor", turboRow.y < governorHeading.y, true);
            check("sections.turboBelowLimits", limitsHeading.y < turboRow.y, true);
        }
        check("widgets.noFixedCoreLabel", findByName(full, "fixedCoreLabel") === null, true);
        check("cores.allCount", full.displayCores.length, 4);
        check("cores.allIds", full.displayCores.map((core) => core.id).join(","), "0,1,2,3");
        check("cores.coreZeroHasOnlineControl", full.displayCores[0].hasOnline, false);
        if (monitoringBanner) {
            check("banner.hiddenWhenReady", monitoringBanner.visible, false);
        }
        if (monitoringLabel) {
            check("banner.explainsSetup", monitoringLabel.text.indexOf("one-time system setup") >= 0, true);
        }
        if (immutableBanner) {
            check("immutable.hiddenOnMutableSystem", immutableBanner.visible, false);
            full.state = Object.assign({}, mockState(), {
                immutable: { detected: true, reason: "ostree" }
            });
            check("immutable.visibleOnImmutableSystem", immutableBanner.visible, true);
            full.helperInstalled = false;
            if (monitoringLabel) {
                check("immutable.controlsCopy", monitoringLabel.text.indexOf("cannot be installed") >= 0, true);
            }
            if (enableControls) {
                check("immutable.installButtonDisabled", enableControls.enabled, false);
            }
            full.state = mockState();
            full.helperInstalled = true;
        }
        if (approvalHint) {
            check("approval.hiddenAfterReady", approvalHint.visible, false);
        }
        if (enableControls) {
            check("controlsButton.text", enableControls.text, "Enable CPU controls…");
            check("controlsButton.signal", helperInstallSignaled, false);
            full.helperInstalled = false;
            check("banner.visibleWhenReadOnly", monitoringBanner.visible, true);
            if (approvalHint) {
                check("approval.visibleBeforeSetup", approvalHint.visible, true);
                check("approval.readOnlyText", approvalHint.text, "Monitoring only");
            }
            check("controlsButton.enabledReadOnly", enableControls.enabled, true);
            if (governorCombo) check("controls.governorDisabledReadOnly", governorCombo.enabled, false);
            if (minSlider) check("controls.minDisabledReadOnly", minSlider.enabled, false);
            if (maxSlider) check("controls.maxDisabledReadOnly", maxSlider.enabled, false);
            if (boostSwitch) check("controls.boostDisabledReadOnly", boostSwitch.enabled, false);
            if (irqbalanceSwitch) check("controls.irqbalanceDisabledReadOnly", irqbalanceSwitch.enabled, false);
            full.helperSetupRunning = true;
            check("controlsButton.disabledWhileInstalling", enableControls.enabled, false);
            check("controlsButton.busyText", enableControls.text, "Enabling…");
            full.helperSetupRunning = false;
            enableControls.clicked();
            check("controlsButton.signal", helperInstallSignaled, true);
            full.helperInstalled = true;
            check("banner.hiddenAfterReady", monitoringBanner.visible, false);
            if (governorCombo) check("controls.governorEnabledReady", governorCombo.enabled, true);
            if (minSlider) check("controls.minEnabledReady", minSlider.enabled, true);
            if (maxSlider) check("controls.maxEnabledReady", maxSlider.enabled, true);
            if (boostSwitch) check("controls.boostEnabledReady", boostSwitch.enabled, true);
            if (irqbalanceSwitch) check("controls.irqbalanceEnabledReady", irqbalanceSwitch.enabled, true);
        }
        if (contentLayout) {
            check("layout.fillsPopupWidth", Math.abs(contentLayout.width - full.width) < 0.01, true);
        }
        check("layout.minimumBelowPreferred", full.popupMinimumWidth < full.popupPreferredWidth, true);
        check("layout.defaultWidth", full.popupPreferredWidth, Kirigami.Units.gridUnit * 40);
        check("layout.minimumWidth", full.popupMinimumWidth, Kirigami.Units.gridUnit * 24);
        check("layout.canShrinkForDrag", full.popupPreferredWidth > full.popupMinimumWidth, true);
        if (reloadButton) {
            check("reloadButton.iconOnly", reloadButton.text, "");
            check("reloadButton.icon", reloadButton.icon.name, "view-refresh");
            check("reloadButton.signal", reloadSignaled, false);
            full.applyPending = true;
            check("reloadButton.disabledWhileApplying", reloadButton.enabled, false);
            full.applyPending = false;
            check("reloadButton.enabledAfterApply", reloadButton.enabled, true);
            reloadButton.clicked();
            check("reloadButton.signal", reloadSignaled, true);
            reloadButton.clicked();
            check("reloadButton.repeatSignal", reloadSignaled, true);
        }
        if (footerRow && reloadButton && configureButton) {
            check("footer.reloadOnRight", reloadButton.x > footerRow.width * 0.5, true);
            check("footer.configureOnRight", configureButton.x > reloadButton.x, true);
        }
        if (infoMessage && footerRow) {
            full.infoMessage = "Settings applied";
            check("footer.infoMessageVisible", infoMessage.visible, true);
            check("footer.infoMessageText", infoMessage.text, "Settings applied");
            check("footer.infoMessageAboveButtons", infoMessage.y < footerRow.y, true);
            full.infoMessage = "";
        }
        // A mixed aggregate must offer the neutral Mixed entry first.
        const mixedState = Object.assign({}, mockState(), {
            governor: "mixed",
            governorMixed: true
        });
        full.state = mixedState;
        check("governor.mixedItems", full.governorItems.indexOf("Mixed") >= 0, true);
        check("governor.mixedIndex", full.governorIndex, 0);
        full.state = mockState();

        // Userspace must be hidden when the CPU exposes no selectable set of
        // frequencies, and shown when both the governor and frequencies exist.
        if (userspaceRow) {
            const noUserspaceFrequencies = Object.assign({}, mockState(), {
                governor: "userspace",
                capabilities: Object.assign({}, mockState().capabilities, { userspace: true }),
                availableFrequencies: ""
            });
            full.state = noUserspaceFrequencies;
            check("userspace.hiddenWithoutFrequencies", userspaceRow.visible, false);
            const withUserspaceFrequencies = Object.assign({}, noUserspaceFrequencies, {
                availableFrequencies: "800000 1200000 1800000"
            });
            full.state = withUserspaceFrequencies;
            check("userspace.visibleWithFrequencies", userspaceRow.visible, true);
            full.state = mockState();
        }

        // Both limit sliders must produce one privileged argument list.
        harness.applyCalls = [];
        full.limitsMinValue = 1200000;
        full.limitsMaxValue = 3000000;
        full.commitLimits();
        check("limits.singleApplyCall", harness.applyCalls.length, 1);
        if (harness.applyCalls.length === 1) {
            check("limits.combinedArgs", harness.applyCalls[0].join(","), "--frequency-min=1200000,--frequency-max=3000000");
        }

        // A profile application is one privileged call; management is local.
        full.profilesJson = JSON.stringify([{
            name: "Test profile",
            governor: "powersave",
            boost: true,
            minFreq: 1200000,
            maxFreq: 3000000,
            coresOnline: [0, 1]
        }]);
        harness.applyCalls = [];
        full.applyNamedProfile("Test profile");
        check("profiles.applySingleCall", harness.applyCalls.length, 1);
        check("profiles.applyActivated", harness.profileActivatedName, "Test profile");
        if (harness.applyCalls.length === 1) {
            check("profiles.applyGovernor", harness.applyCalls[0][0], "--governor=powersave");
        }

        // Save, rename and delete are local configuration operations and must
        // not launch a privileged apply.
        harness.profilesSavedCalls = [];
        harness.profileActivatedName = "";
        harness.applyCalls = [];
        full.profilesJson = "[]";
        full.saveCurrentProfile("Saved profile");
        check("profiles.saveSignal", harness.profilesSavedCalls.length, 1);
        check("profiles.saveActivated", harness.profileActivatedName, "Saved profile");
        check("profiles.saveNoApply", harness.applyCalls.length, 0);
        const savedJson = harness.profilesSavedCalls.length > 0 ? harness.profilesSavedCalls[0] : "[]";
        const savedProfiles = JSON.parse(savedJson);
        check("profiles.savedName", savedProfiles[0].name, "Saved profile");
        full.profilesJson = savedJson;

        harness.profilesSavedCalls = [];
        full.renameProfile("Saved profile", "Renamed profile");
        check("profiles.renameSignal", harness.profilesSavedCalls.length, 1);
        const renamedProfiles = JSON.parse(harness.profilesSavedCalls.length > 0 ? harness.profilesSavedCalls[0] : "[]");
        check("profiles.renamedName", renamedProfiles[0].name, "Renamed profile");
        full.profilesJson = harness.profilesSavedCalls.length > 0 ? harness.profilesSavedCalls[0] : "[]";

        harness.profilesSavedCalls = [];
        full.deleteProfile("Renamed profile");
        check("profiles.deleteSignal", harness.profilesSavedCalls.length, 1);
        const deletedProfiles = JSON.parse(harness.profilesSavedCalls.length > 0 ? harness.profilesSavedCalls[0] : "[]");
        check("profiles.deletedCount", deletedProfiles.length, 0);
        check("profiles.manageNoApply", harness.applyCalls.length, 0);
        full.profilesJson = "[]";

        // The irqbalance switch must only produce the fixed service action.
        if (irqbalanceSwitch) {
            harness.applyCalls = [];
            full.commitIrqbalance(true);
            check("irqbalance.disableSingleCall", harness.applyCalls.length, 1);
            if (harness.applyCalls.length === 1) {
                check("irqbalance.disableArgs", harness.applyCalls[0].join(","), "--irqbalance=disable");
            }
            full.commitIrqbalance(false);
            check("irqbalance.enableArgs", harness.applyCalls[1].join(","), "--irqbalance=enable");

            full.state = Object.assign({}, mockState(), {
                irqbalanceService: { available: true, enabled: false, running: false, state: "disabled" }
            });
            check("irqbalance.checkedWhenDisabled", irqbalanceSwitch.checked, true);
            full.state = Object.assign({}, mockState(), {
                irqbalanceService: { available: false, enabled: false, running: false, state: "unavailable" }
            });
            check("irqbalance.hiddenWhenUnavailable", irqbalanceSwitch.visible, false);
            full.state = Object.assign({}, mockState(), {
                irqbalance: false
            });
            if (irqbalanceDetectedLabel) {
                check("irqbalance.hiddenWhenNotDetected", irqbalanceDetectedLabel.visible, false);
            }
            full.state = mockState();
        }
        if (!flickable || !column || !scrollbar || !loadLabel) {
            finish();
            return;
        }
        const expectedAsNeeded = QQC2.ScrollBar.AsNeeded;
        const expectedAlwaysOff = QQC2.ScrollBar.AlwaysOff;
        check("scrollbar.on.policy", scrollbar.policy, expectedAsNeeded);
        check("scrollbar.on.inset", full.contentWidthInset, Kirigami.Units.gridUnit * 2);
        check("scrollbar.on.columnWidth", column.width, flickable.width - full.contentWidthInset);
        check("load.on.visible", loadLabel.visible, true);
        const live = Qt.application.arguments.length >= 3 ? Qt.application.arguments.slice(-3) : ["0.42", "0.35", "0.28"];
        check("load.on.text", loadLabel.text, "Load " + live.join(" "));

        full.showScrollbar = false;
        full.showSystemLoad = false;
        Qt.callLater(function() {
            check("scrollbar.off.policy", scrollbar.policy, expectedAlwaysOff);
            check("scrollbar.off.inset", full.contentWidthInset, Kirigami.Units.smallSpacing * 2);
            check("scrollbar.off.columnWidth", column.width, flickable.width - full.contentWidthInset);
            check("scrollbar.off.noDeadGutter", column.width > (flickable.width - Kirigami.Units.gridUnit * 2), true);
            check("load.off.visible", loadLabel.visible, false);
            finish();
        });
    }

    function finish() {
        for (let i = 0; i < results.length; ++i) console.log("HARNESS " + results[i]);
        console.log("HARNESS_CASES=" + results.length + " FAILURES=" + failures);
        console.log(failures === 0 ? "HARNESS_RESULT=PASS" : "HARNESS_RESULT=FAIL");
        Qt.exit(failures === 0 ? 0 : 1);
    }
}
