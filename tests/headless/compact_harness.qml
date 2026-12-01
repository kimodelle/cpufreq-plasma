import QtQuick
import "../../contents/ui/cpufreq.js" as CpuFreq

Item {
    id: harness
    width: 500
    height: 80

    property var compactComponent: null
    property var compact: null
    property int failures: 0
    property var results: []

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

    function isMonochromeCpuIcon(source) {
        return /cpu-(dark|light)mode\.svg$/.test(String(source));
    }

    function visibleCpuIcons(node) {
        let count = 0;
        if (!node) return 0;
        if (node.objectName === "fallbackCpuIcon" && node.visible && isMonochromeCpuIcon(node.source)) {
            count += 1;
        }
        const kids = node.children || [];
        for (let i = 0; i < kids.length; ++i) {
            count += visibleCpuIcons(kids[i]);
        }
        return count;
    }

    function check(name, actual, expected) {
        const ok = String(actual) === String(expected);
        if (!ok) failures += 1;
        results.push((ok ? "PASS " : "FAIL ") + name + " actual=" + actual + " expected=" + expected);
    }

    function config(showFrequency, showLabel, labelText, sidePadding = 8) {
        return {
            showFrequency: showFrequency,
            showUnits: true,
            showGovernor: false,
            showLabel: showLabel,
            labelText: labelText,
            panelSidePadding: sidePadding,
            settingsVersion: 1,
            useCustomColors: false,
            colorNormal: "#ffffff",
            colorWarning: "#ffaa00",
            colorCritical: "#ff0000"
        };
    }

    Component.onCompleted: {
        compactComponent = Qt.createComponent("../../contents/ui/CompactRepresentation.qml");
        if (!compactComponent || compactComponent.status !== Component.Ready) {
            console.log("HARNESS_ERROR=" + (compactComponent ? compactComponent.errorString() : "component-null"));
            Qt.exit(1);
            return;
        }
        compact = compactComponent.createObject(harness, {
            width: 400,
            height: 40,
            configuration: config(false, false, "CPU"),
            state: ({ governor: "" }),
            effectiveFreqs: [2000000, 3000000],
            statusLevel: 0,
            textScale: 1.0
        });
        if (!compact) {
            console.log("HARNESS_ERROR=createObject-null");
            Qt.exit(1);
            return;
        }
        Qt.callLater(runCases);
    }

    function runCases() {
        const cases = [
            { name: "both-off", frequency: false, label: false, text: "CPU", icon: true, freq: false, custom: false },
            { name: "frequency-only", frequency: true, label: false, text: "CPU", icon: false, freq: true, custom: false },
            { name: "label-only", frequency: false, label: true, text: "CPU", icon: false, freq: false, custom: true },
            { name: "both-on", frequency: true, label: true, text: "CPU", icon: false, freq: true, custom: true },
            { name: "empty-label", frequency: false, label: true, text: "", icon: true, freq: false, custom: false }
        ];
        for (let i = 0; i < cases.length; ++i) {
            const c = cases[i];
            compact.configuration = config(c.frequency, c.label, c.text);
            compact.update();
            const icon = findByName(compact, "fallbackCpuIcon");
            const freq = findByName(compact, "frequencyLabel");
            const custom = findByName(compact, "customLabel");
            check(c.name + ".fallbackFlag", compact.showFallbackIcon, c.icon);
            check(c.name + ".iconVisible", icon ? icon.visible : "missing", c.icon);
            check(c.name + ".freqVisible", freq ? freq.visible : "missing", c.freq);
            check(c.name + ".customVisible", custom ? custom.visible : "missing", c.custom);
            check(c.name + ".visibleCpuCount", visibleCpuIcons(compact), c.icon ? 1 : 0);
            if (c.freq) {
                check(c.name + ".frequencyText", freq.text, "3.00 GHz");
                check(c.name + ".frequencyNotClipped", freq.width + 0.01 >= freq.implicitWidth, true);
            }
            if (c.custom) {
                check(c.name + ".customText", custom.text, c.text);
                check(c.name + ".customNotClipped", custom.width + 0.01 >= custom.implicitWidth, true);
            }
            if (c.icon) {
                check(c.name + ".iconRendered", icon !== null && icon.width > 0 && icon.height > 0, true);
                check(c.name + ".iconSource", icon !== null && isMonochromeCpuIcon(icon.source), true);
            }
        }
        compact.configuration = {
            showFrequency: false,
            showUnits: true,
            showGovernor: false,
            showLabel: false,
            labelText: "CPU",
            useCustomColors: false,
            colorNormal: "#ffffff",
            colorWarning: "#ffaa00",
            colorCritical: "#ff0000"
        };
        check("padding.default.flag", compact.panelHorizontalPadding, 0);
        check("padding.default.noExtraWidth", Math.abs(compact.implicitWidth - findByName(compact, "compactLayout").implicitWidth) < 0.01, true);
        const stale = { panelSidePadding: 8, settingsVersion: 0, popupWidth: 1224, popupHeight: 487 };
        check("migration.effectiveStalePadding", CpuFreq.effectivePanelSidePadding(stale), 0);
        check("migration.migrate", CpuFreq.migratePanelSettings(stale), true);
        check("migration.padding", stale.panelSidePadding, 0);
        check("migration.popupWidth", stale.popupWidth, 0);
        check("migration.popupHeight", stale.popupHeight, 0);
        check("migration.version", stale.settingsVersion, 2);
        const explicit = { panelSidePadding: 8, settingsVersion: 2, popupWidth: 900, popupHeight: 500 };
        check("migration.explicitPadding", CpuFreq.effectivePanelSidePadding(explicit), 8);
        check("migration.explicitNoRepeat", CpuFreq.migratePanelSettings(explicit), false);
        check("migration.explicitPopupWidth", explicit.popupWidth, 900);
        const versionOne = { panelSidePadding: 8, settingsVersion: 1, popupWidth: 1224, popupHeight: 487 };
        check("migration.versionOneMigrates", CpuFreq.migratePanelSettings(versionOne), true);
        check("migration.versionOnePopupWidth", versionOne.popupWidth, 0);
        check("migration.versionOnePopupHeight", versionOne.popupHeight, 0);
        check("migration.versionOnePadding", versionOne.panelSidePadding, 0);
        check("migration.versionOneVersion", versionOne.settingsVersion, 2);
        const statusState = { load: { percent: 5 } };
        check("thresholds.zeroValid", CpuFreq.statusLevel(statusState, 0, 90), 1);
        check("thresholds.zeroMessage", CpuFreq.statusMessages(statusState, 0, 90)[0], "System busy: load at 5%");
        check("thresholds.invalidDefaults", CpuFreq.statusLevel({ load: { percent: 75 } }, undefined, undefined), 1);

        compact.configuration = config(false, false, "CPU", 0);
        const zeroWidth = compact.implicitWidth;
        check("padding.zero.flag", compact.panelHorizontalPadding, 0);
        check("padding.zero.noExtraWidth", Math.abs(zeroWidth - findByName(compact, "compactLayout").implicitWidth) < 0.01, true);
        check("width.auto", compact.implicitWidth, compact.autoCompactWidth);

        compact.configuration = config(false, false, "CPU", 12);
        check("padding.twelve.flag", compact.panelHorizontalPadding, 12);
        check("padding.twelve.widthDelta", compact.implicitWidth - zeroWidth, 24);

        const governorConfig = config(true, true, "CPU", 0);
        governorConfig.showGovernor = true;
        compact.configuration = governorConfig;
        compact.state = ({ governor: "powersave" });
        compact.update();
        const governor = findByName(compact, "governorLabel");
        check("governor.visible", governor ? governor.visible : "missing", true);
        check("governor.text", governor ? governor.text : "missing", "powersave");

        compact.statusLevel = 1;
        compact.configuration = Object.assign({}, governorConfig, {
            useCustomColors: true,
            colorWarning: "#123456"
        });
        compact.update();
        const dot = findByName(compact, "statusDot");
        const frequency = findByName(compact, "frequencyLabel");
        check("colors.dotVisible", dot ? dot.visible : "missing", true);
        check("colors.warningDot", dot ? String(dot.color).toLowerCase() : "missing", "#123456");
        check("colors.warningText", frequency ? String(frequency.color).toLowerCase() : "missing", "#123456");
        compact.statusLevel = 0;
        compact.state = ({ governor: "" });
        for (let i = 0; i < results.length; ++i) console.log("HARNESS " + results[i]);
        console.log("HARNESS_CASES=" + results.length + " FAILURES=" + failures);
        console.log(failures === 0 ? "HARNESS_RESULT=PASS" : "HARNESS_RESULT=FAIL");
        Qt.exit(failures === 0 ? 0 : 1);
    }
}
