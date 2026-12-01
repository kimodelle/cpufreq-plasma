import QtQuick
import "../../contents/ui/cpufreq.js" as CpuFreq

Item {
    id: harness
    width: 400
    height: 100
    property int failures: 0
    property var results: []

    function check(name, actual, expected) {
        const ok = String(actual) === String(expected);
        if (!ok) failures += 1;
        results.push((ok ? "PASS " : "FAIL ") + name + " actual=" + actual + " expected=" + expected);
    }

    Component.onCompleted: {
        check("override.empty", CpuFreq.parsePowerOverride(""), null);
        check("override.invalid", CpuFreq.parsePowerOverride("{not json"), null);
        check("override.no-source", CpuFreq.parsePowerOverride('{"plugged":false}'), null);

        const battery = CpuFreq.parsePowerOverride('{"hasBattery":true,"hasPlugged":true,"plugged":false,"percent":18}');
        check("override.battery.valid", battery !== null, true);
        check("override.battery.plugged", battery.plugged, false);
        check("override.battery.percent", battery.percent, 18);
        check("override.battery.source", battery.source, "injected");
        const ac = CpuFreq.parsePowerOverride('{"hasBattery":true,"hasPlugged":true,"plugged":true,"percent":82}');
        check("override.ac.plugged", ac.plugged, true);

        const config = {
            autoswitchEnabled: true,
            batteryThreshold: 30,
            acProfile: "AC Audit",
            batteryProfile: "Battery Audit"
        };
        const onBattery = CpuFreq.autoSwitchAction(config, battery);
        check("autoswitch.battery.target", onBattery.profileName, "Battery Audit");
        check("autoswitch.battery.marker", onBattery.marker, "battery:Battery Audit");
        const onAc = CpuFreq.autoSwitchAction(config, ac);
        check("autoswitch.ac.target", onAc.profileName, "AC Audit");
        check("autoswitch.ac.marker", onAc.marker, "ac:AC Audit");
        check("autoswitch.disabled", CpuFreq.autoSwitchAction({
            autoswitchEnabled: false,
            batteryThreshold: 30,
            acProfile: "AC Audit",
            batteryProfile: "Battery Audit"
        }, battery), null);
        check("autoswitch.no-target", CpuFreq.autoSwitchAction({
            autoswitchEnabled: true,
            batteryThreshold: 30,
            acProfile: "",
            batteryProfile: ""
        }, battery), null);
        check("autoswitch.threshold-edge", CpuFreq.autoSwitchAction(config, {
            plugged: false,
            percent: 30
        }).profileName, "Battery Audit");
        check("autoswitch.threshold-above", CpuFreq.autoSwitchAction(config, {
            plugged: false,
            percent: 31
        }).profileName, "AC Audit");

        const state = {
            cores: [
                { id: 0, online: true, hasOnline: false },
                { id: 1, online: true, hasOnline: true },
                { id: 2, online: true, hasOnline: true },
                { id: 3, online: true, hasOnline: true }
            ]
        };
        const batteryProfile = {
            governor: "powersave",
            minFreq: 1200000,
            maxFreq: 3000000,
            boost: false,
            coresOnline: [0, 1, 2]
        };
        const batteryArgs = CpuFreq.buildApplyArguments(batteryProfile, state);
        check("profile.battery.args", batteryArgs.join(","), "--governor=powersave,--frequency-min=1200000,--frequency-max=3000000,--boost=0,--core=3:off");
        const acProfile = {
            governor: "performance",
            minFreq: 1200000,
            maxFreq: 3500000,
            boost: true,
            coresOnline: [0, 1, 2, 3]
        };
        const acArgs = CpuFreq.buildApplyArguments(acProfile, state);
        check("profile.ac.args", acArgs.join(","), "--governor=performance,--frequency-min=1200000,--frequency-max=3500000,--boost=1");

        for (let i = 0; i < results.length; ++i) console.log("HARNESS " + results[i]);
        console.log("HARNESS_CASES=" + results.length + " FAILURES=" + failures);
        console.log(failures === 0 ? "HARNESS_RESULT=PASS" : "HARNESS_RESULT=FAIL");
        Qt.exit(failures === 0 ? 0 : 1);
    }
}
