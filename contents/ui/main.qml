/*
    SPDX-FileCopyrightText: 2026 kimodelle
    SPDX-License-Identifier: GPL-3.0-or-later
*/

import QtQuick

import org.kde.kirigami as Kirigami
import org.kde.ksysguard.sensors as Sensors
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasmoid
import org.kde.plasma.plasma5support as Plasma5Support

import "cpufreq.js" as CpuFreq

PlasmoidItem {
    id: root

    preferredRepresentation: compactRepresentation
    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground | PlasmaCore.Types.ConfigurableBackground

    // Read-only monitoring can use the helper shipped in the widget. Once the
    // privileged system files are installed, both reads and applies prefer the
    // system helper so they exercise the same executable the polkit policy
    // authorizes. The packaged helper remains the fallback.
    // testSystemHelperPath is empty in normal use. When it is set, the widget
    // reads through that path instead of the installed helper, so the
    // fallback/resume path can be exercised on a live machine without touching
    // /usr.
    readonly property string systemHelperPath: {
        const override = String(Plasmoid.configuration.testSystemHelperPath || "");
        return override !== "" ? override : "/usr/local/libexec/cpufreq-widget/cpufreqctl";
    }
    readonly property string packagedHelperPath: String(Qt.resolvedUrl("../bin/cpufreqctl")).replace(/^file:\/\//, "")
    readonly property bool helperInstalled: state.helper
        ? Boolean(state.helper.ready !== undefined ? state.helper.ready : state.helper.installed)
        : false
    // The privileged helper can disappear while the widget is running, for
    // example when an OS update replaces /usr. Reads through it then produce no
    // JSON, the helper state would never be re-evaluated, and monitoring would
    // stall until plasmashell restarted. After a failed read, fall back to the
    // bundled helper and retry the installed one after a cool-down.
    property bool systemHelperUnavailable: false
    property double systemHelperRetryAt: 0
    readonly property string helperPath: helperInstalled && !systemHelperUnavailable
        ? systemHelperPath
        : packagedHelperPath
    readonly property string helperInvocation: "bash " + CpuFreq.shellQuote(helperPath)
    readonly property string readCommand: helperInvocation + " --json"
    readonly property string installerPath: String(Qt.resolvedUrl("../bin/install-system.sh")).replace(/^file:\/\//, "")
    readonly property string installerCommand: "/usr/bin/pkexec " + CpuFreq.shellQuote(installerPath)
    property bool helperSetupRunning: false
    readonly property int refreshInterval: Math.max(500, Plasmoid.configuration.updateInterval)
    readonly property real textScale: Plasmoid.configuration.textResizeEnabled
        ? Math.max(0.75, Math.min(2.0, Plasmoid.configuration.textScalePercent / 100))
        : 1.0

    property var state: ({})
    // The Plasma powermanagement engine is authoritative for AC/battery
    // events. The helper's /sys/class/power_supply snapshot remains a
    // fallback for environments where the engine is unavailable.
    property var powerEngine: ({ hasBattery: false, hasPlugged: false, plugged: true, percent: -1 })
    // testPowerState is empty in normal use. When non-empty, the same
    // production autoswitch path consumes this deterministic payload so
    // AC/battery transitions can be exercised without battery hardware.
    readonly property var injectedPower: CpuFreq.parsePowerOverride(Plasmoid.configuration.testPowerState)
    readonly property var effectivePower: {
        const injected = root.injectedPower;
        if (injected) {
            return injected;
        }
        const helperPower = state && state.power ? state.power : ({});
        const engine = powerEngine || ({});
        const engineHasPlugged = engine.hasPlugged === true;
        const engineHasBattery = engine.hasBattery === true;
        const helperPercent = Number(helperPower.percent);
        const enginePercent = Number(engine.percent);
        const percent = engineHasBattery && enginePercent >= 0 ? enginePercent : helperPercent;
        return {
            plugged: engineHasPlugged ? Boolean(engine.plugged) : Boolean(helperPower.plugged),
            percent: isFinite(percent) ? percent : -1,
            hasBattery: engineHasBattery,
            source: engineHasPlugged || engineHasBattery ? "powermanagement" : "sysfs"
        };
    }
    property var sensorFreqs: []
    property var effectiveFreqs: []
    property bool readPending: false
    property bool applyPending: false
    property string errorMessage: ""
    property string infoMessage: ""

    readonly property int coreCount: state.cores ? state.cores.length : 0
    readonly property int maximumFrequency: CpuFreq.maxFrequency(effectiveFreqs)
    readonly property int statusLevel: CpuFreq.statusLevel(state, Plasmoid.configuration.warningThreshold, Plasmoid.configuration.criticalThreshold)
    readonly property string toolTip: CpuFreq.tooltipText(state, effectiveFreqs, Plasmoid.configuration.warningThreshold, Plasmoid.configuration.criticalThreshold, {
        showSystemLoad: Plasmoid.configuration.showSystemLoad,
        showFrequency: Plasmoid.configuration.showFrequency,
        showGovernor: Plasmoid.configuration.showGovernor,
        translate: i18n
    })

    // Restore the last profile once per session, then keep the AC/battery
    // autoswitch in sync with the current power state.
    property bool restoredThisSession: false
    property string lastAutoSwitch: ""

    toolTipMainText: CpuFreq.tooltipTitle(Plasmoid.configuration, i18n("CPU Frequency"))
    toolTipSubText: root.toolTip

    Component.onCompleted: CpuFreq.migratePanelSettings(Plasmoid.configuration)


    function updateEffectiveFrequencies() {
        root.effectiveFreqs = CpuFreq.effectiveFrequencies(root.state, root.sensorFreqs);
    }

    function handleSensorFrequency(sensorIndex, value, unit) {
        const kHz = CpuFreq.toKhz(value, unit);
        const next = root.sensorFreqs.slice();
        // Keep an explicit invalid marker so effectiveFrequencies() falls
        // back to the helper's sysfs value instead of retaining a stale
        // sensor sample after a sensor goes away or reports invalid data.
        next[sensorIndex] = kHz > 0 ? kHz : 0;
        root.sensorFreqs = next;
        root.updateEffectiveFrequencies();
    }

    function refresh() {
        if (root.readPending || root.applyPending) {
            return;
        }
        root.readPending = true;
        readTimeout.restart();
        readSource.connectSource(root.readCommand);
    }

    function reloadWidget() {
        if (root.applyPending) {
            root.infoMessage = i18n("Waiting for the current settings change to finish");
            return;
        }
        // The executable source stays connected after delivering a result.
        // Disconnect it first so a reload always starts a fresh read; keep the
        // last good state on screen until the new data arrives.
        readTimeout.stop();
        readSource.disconnectSource(root.readCommand);
        root.readPending = false;
        root.errorMessage = "";
        root.infoMessage = i18n("Reloading CPU data…");
        pollTimer.restart();
        root.refresh();
    }

    function handleRead(data) {
        readTimeout.stop();
        root.readPending = false;
        const parsed = CpuFreq.parseState(data && data["stdout"] ? data["stdout"] : "");
        if (!parsed) {
            if (root.helperInstalled && !root.systemHelperUnavailable) {
                readSource.disconnectSource(root.readCommand);
                root.systemHelperUnavailable = true;
                root.systemHelperRetryAt = Date.now() + CpuFreq.systemHelperRetryInterval();
                root.readPending = false;
                root.errorMessage = "";
                root.infoMessage = i18n("Installed helper is no longer available. Using the bundled helper until CPU controls are installed again.");
                pollTimer.restart();
                root.refresh();
                return;
            }
            root.errorMessage = i18n("Could not read CPU frequency information from sysfs.");
            return;
        }
        // Resume using the installed helper once it answers again and the
        // cool-down has expired.
        if (CpuFreq.shouldRetrySystemHelper(root.systemHelperUnavailable,
                parsed.helper ? parsed.helper.ready : false,
                Date.now(), root.systemHelperRetryAt)) {
            root.systemHelperUnavailable = false;
        }
        root.state = parsed;
        root.errorMessage = "";
        root.updateEffectiveFrequencies();
        root.onStateAvailable();
    }

    function applyArguments(args) {
        if (!args || args.length === 0) {
            return;
        }
        if (!root.helperInstalled) {
            root.errorMessage = i18n("Monitoring only: install CPU controls with the Enable CPU controls button first.");
            return;
        }
        if (root.applyPending) {
            return;
        }
        root.applyPending = true;
        root.errorMessage = "";
        root.infoMessage = "";
        if (root.injectedPower) {
            // Test-only audit line; inert during normal engine/sysfs use.
            console.log("CPUFREQ_TEST_APPLY " + args.join(" "));
        }
        applySource.connectSource(root.helperInvocation + " --apply " + args.join(" "));
    }

    function handleApply(data) {
        root.applyPending = false;
        const result = CpuFreq.parseJson(data && data["stdout"] ? data["stdout"] : "");
        if (result && result.ok) {
            root.infoMessage = result.dryRun ? i18n("Dry run completed") : i18n("Settings applied");
            root.errorMessage = "";
            refreshLater.restart();
            return;
        }
        if (result && result.error === "helper-missing") {
            root.errorMessage = i18n("Monitoring only: install CPU controls with the Enable CPU controls button first.");
            return;
        }
        const details = result && result.errors && result.errors.length > 0
            ? result.errors.join(" ")
            : String(data && data["stderr"] ? data["stderr"] : "").trim();
        root.errorMessage = details !== "" ? details : i18n("Could not apply the CPU settings.");
    }

    function helperExitCode(data) {
        const raw = data && (data["exit code"] !== undefined
            ? data["exit code"]
            : (data.exitCode !== undefined ? data.exitCode : data["exit-code"]));
        const code = Number(raw);
        return isNaN(code) ? -1 : code;
    }

    function handleHelperInstall(data) {
        helperInstallTimeout.stop();
        root.helperSetupRunning = false;
        const code = root.helperExitCode(data);
        if (code === 0) {
            root.systemHelperUnavailable = false;
            root.errorMessage = "";
            root.infoMessage = i18n("CPU controls enabled. Refreshing capabilities…");
            root.reloadWidget();
            return;
        }
        const stderr = String(data && data["stderr"] ? data["stderr"] : "").trim();
        const stdout = String(data && data["stdout"] ? data["stdout"] : "").trim();
        if (code === 126 || code === 127) {
            root.infoMessage = "";
            root.errorMessage = i18n("Setup was canceled. Monitoring remains available.");
            return;
        }
        const detail = stderr || stdout;
        root.infoMessage = "";
        root.errorMessage = detail !== ""
            ? detail
            : i18n("Could not enable CPU controls. Nothing was changed.");
    }

    function installHelper() {
        if (root.helperInstalled || root.helperSetupRunning) {
            return;
        }
        root.helperSetupRunning = true;
        root.errorMessage = "";
        root.infoMessage = i18n("Waiting for administrator authentication…");
        helperInstallTimeout.restart();
        helperInstallSource.connectSource(root.installerCommand);
    }

    function applyProfile(profile) {
        Plasmoid.configuration.activeProfile = profile.name;
        const args = CpuFreq.buildApplyArguments(profile, root.state);
        if (args.length === 0) {
            root.infoMessage = i18n("Settings already match the profile");
            return;
        }
        root.applyArguments(args);
    }

    function findConfiguredProfile(name) {
        return CpuFreq.findProfile(CpuFreq.parseProfiles(Plasmoid.configuration.profiles), name);
    }

    function onStateAvailable() {
        if (!root.restoredThisSession) {
            root.restoredThisSession = true;
            if (Plasmoid.configuration.restoreProfile && Plasmoid.configuration.activeProfile !== "") {
                const profile = root.findConfiguredProfile(Plasmoid.configuration.activeProfile);
                if (profile) {
                    root.applyProfile(profile);
                }
            }
        }
        root.maybeAutoSwitch();
    }

    function maybeAutoSwitch() {
        if (!Plasmoid.configuration.autoswitchEnabled) {
            return;
        }
        if (!root.state || root.state.ok !== true) {
            return;
        }
        const power = root.effectivePower;
        if (!power) {
            return;
        }
        const action = CpuFreq.autoSwitchAction(Plasmoid.configuration, power);
        if (!action) {
            return;
        }
        if (root.lastAutoSwitch === action.marker) {
            return;
        }
        const profile = root.findConfiguredProfile(action.profileName);
        if (!profile) {
            return;
        }
        root.lastAutoSwitch = action.marker;
        root.applyProfile(profile);
    }

    compactRepresentation: CompactRepresentation {
        state: root.state
        effectiveFreqs: root.effectiveFreqs
        statusLevel: root.statusLevel
        textScale: root.textScale
        onClicked: root.expanded = !root.expanded
    }

    fullRepresentation: FullRepresentation {
        state: root.state
        effectiveFreqs: root.effectiveFreqs
        applyPending: root.applyPending
        errorMessage: root.errorMessage
        infoMessage: root.infoMessage
        helperInstalled: root.helperInstalled
        helperSetupRunning: root.helperSetupRunning
        textScale: 1.0
        animateCoreBars: Plasmoid.configuration.animateCoreBars
        compactCoreBars: Plasmoid.configuration.compactCoreBars
        showSystemLoad: Plasmoid.configuration.showSystemLoad
        showScrollbar: Plasmoid.configuration.showScrollbar
        profilesJson: Plasmoid.configuration.profiles
        activeProfile: Plasmoid.configuration.activeProfile
        onApplyRequested: (args) => root.applyArguments(args)
        onProfilesSaved: (json) => { Plasmoid.configuration.profiles = json; }
        onProfileActivated: (name) => { Plasmoid.configuration.activeProfile = name; }
        onReloadRequested: root.reloadWidget()
        onHelperInstallRequested: root.installHelper()
    }

    Timer {
        id: helperInstallTimeout
        interval: 180000
        repeat: false
        onTriggered: {
            if (!root.helperSetupRunning) {
                return;
            }
            helperInstallSource.disconnectSource(root.installerCommand);
            root.helperSetupRunning = false;
            root.infoMessage = "";
            root.errorMessage = i18n("Timed out waiting for administrator authentication. Nothing was changed.");
        }
    }

    Timer {
        id: readTimeout
        interval: Math.max(8000, root.refreshInterval * 2)
        repeat: false
        onTriggered: {
            if (!root.readPending) {
                return;
            }
            readSource.disconnectSource(root.readCommand);
            root.readPending = false;
            root.errorMessage = i18n("Timed out while reading CPU data.");
        }
    }

    Plasma5Support.DataSource {
        id: readSource
        engine: "executable"
        onNewData: (sourceName, data) => {
            // Executable sources are one-shot sources. Disconnect after each
            // result so the poll timer can actually start the next command.
            readSource.disconnectSource(sourceName);
            root.handleRead(data);
        }
    }

    Plasma5Support.DataSource {
        id: helperInstallSource
        engine: "executable"
        onNewData: (sourceName, data) => {
            helperInstallSource.disconnectSource(sourceName);
            root.handleHelperInstall(data);
        }
    }

    Plasma5Support.DataSource {
        id: applySource
        engine: "executable"
        onNewData: (sourceName, data) => {
            applySource.disconnectSource(sourceName);
            root.handleApply(data);
        }
    }

    // Plasma 6 exposes AC state as "AC Adapter" and the cumulative battery
    // percentage as "Battery". Keep the engine as the event source and use
    // the helper's sysfs snapshot only until each source has reported.
    Plasma5Support.DataSource {
        id: powerSource
        engine: "powermanagement"
        connectedSources: ["Battery", "AC Adapter"]
        onNewData: (sourceName, data) => {
            const next = Object.assign({}, root.powerEngine);
            if (sourceName === "Battery") {
                if (data["Has Battery"] !== undefined) {
                    next.hasBattery = Boolean(data["Has Battery"]);
                }
                if (data["Percent"] !== undefined) {
                    next.percent = Number(data["Percent"]);
                }
            } else if (sourceName === "AC Adapter" && data["Plugged in"] !== undefined) {
                next.hasPlugged = true;
                next.plugged = Boolean(data["Plugged in"]);
            }
            root.powerEngine = next;
            root.maybeAutoSwitch();
        }
    }

    // Per-core frequency sensors from ksystemstats. If they are missing or
    // invalid, effectiveFrequencies() keeps using the sysfs values.
    Instantiator {
        id: coreSensors
        model: root.coreCount
        delegate: Sensors.Sensor {
            sensorId: "cpu/cpu" + index + "/frequency"
            onValueChanged: root.handleSensorFrequency(index, value, unit)
            Component.onCompleted: root.handleSensorFrequency(index, value, unit)
        }
    }

    Timer {
        id: pollTimer
        interval: root.expanded ? root.refreshInterval : Math.max(2000, root.refreshInterval)
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Timer {
        id: refreshLater
        interval: 600
        repeat: false
        onTriggered: root.refresh()
    }

    Timer {
        id: infoClearTimer
        interval: 4000
        repeat: false
        onTriggered: root.infoMessage = ""
    }

    onInfoMessageChanged: {
        if (root.infoMessage !== "") {
            infoClearTimer.restart();
        }
    }
}
