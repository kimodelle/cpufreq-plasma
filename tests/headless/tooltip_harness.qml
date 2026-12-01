import QtQuick
import "../../contents/ui/cpufreq.js" as CpuFreq

Item {
    property int failures: 0
    property var results: []

    function check(name, condition, detail) {
        if (!condition) failures += 1;
        results.push((condition ? "PASS " : "FAIL ") + name + (detail !== undefined ? " (" + detail + ")" : ""));
    }

    function translateGerman(message, first, second) {
        const map = {
            "%1 threads": "%1 Threads",
            "Driver: %1": "Treiber: %1",
            "Governor: %1": "Taktregler: %1",
            "Average %1": "Durchschnitt %1",
            "Maximum %1": "Maximum %1",
            "Limits %1 – %2": "Grenzen %1 – %2",
            "Load average: %1  •  %2% of online cores": "Durchschnittslast: %1  •  %2 % der Online-Kerne",
            "System overload: load at %1%": "Systemüberlastung: Last bei %1 %",
            "System busy: load at %1%": "System ausgelastet: Last bei %1 %",
            "CPU throttled: %1 lost cycles": "CPU gedrosselt: %1 verlorene Zyklen",
            "irqbalance is running and may disturb core hotplug": "irqbalance läuft und kann das Hotplugging von Kernen beeinträchtigen",
            "Cores use different governors (mixed mode)": "Kerne verwenden unterschiedliche Taktregler (gemischter Modus)"
        };
        let output = map[message] || message;
        if (first !== undefined) output = output.replace("%1", first);
        if (second !== undefined) output = output.replace("%2", second);
        return output;
    }

    Component.onCompleted: {
        const live = Qt.application.arguments.length >= 3 ? Qt.application.arguments.slice(-3) : ["0.42", "0.35", "0.28"];
        const state = {
            model: "Test CPU",
            coreCount: 4,
            driver: "intel_pstate",
            governor: "performance",
            kernel: "6.12",
            limits: { min: 800000, max: 3500000 },
            boost: { supported: true, enabled: true },
            load: { percent: 42, loadavg: live[0], load1: live[0], load5: live[1], load15: live[2] },
            cores: [
                { id: 0, online: true }, { id: 1, online: true },
                { id: 2, online: true }, { id: 3, online: false }
            ]
        };
        const freqs = [1200000, 1800000, 2400000, 0];
        const combos = [false, true];
        for (let i = 0; i < combos.length; ++i) {
            for (let j = 0; j < combos.length; ++j) {
                for (let k = 0; k < combos.length; ++k) {
                    const f = combos[i], g = combos[j], l = combos[k];
                    const text = CpuFreq.tooltipText(state, freqs, 70, 90, {
                        showFrequency: f, showGovernor: g, showSystemLoad: l
                    });
                    const label = "F" + f + "G" + g + "L" + l;
                    check(label + ".frequency", (text.indexOf("Average ") >= 0) === f, "expected=" + f);
                    check(label + ".governor", (text.indexOf("Governor:") >= 0) === g, "expected=" + g);
                    check(label + ".load", (text.indexOf("Load average:") >= 0) === l, "expected=" + l);
                    check(label + ".cores-hidden", text.indexOf("C0  ") < 0 && text.indexOf("C1  ") < 0, "no core rows");
                }
            }
        }
        const titleShown = CpuFreq.tooltipTitle({ showLabel: true, labelText: "Gaming" }, "CPU Frequency");
        const titleHidden = CpuFreq.tooltipTitle({ showLabel: false, labelText: "Gaming" }, "CPU Frequency");
        const titleEmpty = CpuFreq.tooltipTitle({ showLabel: true, labelText: "  " }, "CPU Frequency");
        check("title.shown", titleShown === "Gaming", titleShown);
        check("title.hidden", titleHidden === "CPU Frequency", titleHidden);
        check("title.empty", titleEmpty === "  ", titleEmpty);

        const german = CpuFreq.tooltipText(state, freqs, 70, 90, { translate: translateGerman });
        check("translation.threads", german.indexOf("4 Threads") >= 0, german);
        check("translation.driver", german.indexOf("Treiber: intel_pstate") >= 0, german);
        check("translation.governor", german.indexOf("Taktregler: performance") >= 0, german);
        check("translation.average", german.indexOf("Durchschnitt 1.80 GHz") >= 0, german);
        check("translation.limits", german.indexOf("Grenzen 800 MHz – 3.50 GHz") >= 0, german);
        check("translation.load", german.indexOf("Durchschnittslast:") >= 0, german);
        const germanStatus = CpuFreq.statusMessages({
            load: { percent: 95 },
            governorMixed: true,
            irqbalance: true,
            throttle: { core: 2 }
        }, 70, 90, translateGerman);
        check("translation.status.overload", germanStatus.some((line) => line.indexOf("Systemüberlastung") >= 0), germanStatus.join(" | "));
        check("translation.status.mixed", germanStatus.some((line) => line.indexOf("gemischter Modus") >= 0), germanStatus.join(" | "));

        check("load.three-values", CpuFreq.loadAverages(state) === live.join(" "), CpuFreq.loadAverages(state));
        const withLoad = CpuFreq.tooltipText(state, freqs, 70, 90, {});
        check("cores.all-hidden", withLoad.indexOf("C0  ") < 0 && withLoad.indexOf("C1  ") < 0, "no core rows");
        check("load.exact-text", withLoad.indexOf("Load average: " + live.join(" ")) >= 0, withLoad.split("\n").find((line) => line.indexOf("Load average:") >= 0));
        const withoutLoad = CpuFreq.tooltipText(state, freqs, 70, 90, { showSystemLoad: false });
        check("load.hidden", withoutLoad.indexOf("Load average:") < 0, "no load line");
        check("turbo.hidden", withLoad.indexOf("Turbo boost") < 0, "no turbo line");
        for (let i = 0; i < results.length; ++i) console.log("HARNESS " + results[i]);
        console.log("HARNESS_CASES=" + results.length + " FAILURES=" + failures);
        console.log(failures === 0 ? "HARNESS_RESULT=PASS" : "HARNESS_RESULT=FAIL");
        Qt.exit(failures === 0 ? 0 : 1);
    }
}
