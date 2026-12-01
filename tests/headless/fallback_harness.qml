import QtQuick
import "../../contents/ui/cpufreq.js" as CpuFreq

Item {
    property int failures: 0
    property var results: []

    function check(name, condition, detail) {
        if (!condition) failures += 1;
        results.push((condition ? "PASS " : "FAIL ") + name + (detail !== undefined ? " (" + detail + ")" : ""));
    }

    Component.onCompleted: {
        const interval = CpuFreq.systemHelperRetryInterval();
        check("interval.cool-down", interval === 30000, interval);

        // Mirrors the widget: a failed read through the installed helper marks
        // it unavailable and schedules the retry one cool-down later.
        const failedAt = 1000000;
        const retryAt = failedAt + interval;

        check("retry.not-immediately", !CpuFreq.shouldRetrySystemHelper(true, true, failedAt + 1, retryAt), "t+1");
        check("retry.not-half-way", !CpuFreq.shouldRetrySystemHelper(true, true, failedAt + interval / 2, retryAt), "t+15000");
        check("retry.not-one-ms-early", !CpuFreq.shouldRetrySystemHelper(true, true, retryAt - 1, retryAt), "t+29999");
        check("retry.at-expiry", CpuFreq.shouldRetrySystemHelper(true, true, retryAt, retryAt), "t+30000");
        check("retry.after-expiry", CpuFreq.shouldRetrySystemHelper(true, true, retryAt + 60000, retryAt), "t+90000");

        // The switch back also needs the bundled helper to report the installed
        // files are present again, and only applies while in fallback.
        check("retry.needs-ready-helper", !CpuFreq.shouldRetrySystemHelper(true, false, retryAt + 60000, retryAt), "ready=false");
        check("retry.needs-unavailable-state", !CpuFreq.shouldRetrySystemHelper(false, true, retryAt + 60000, retryAt), "unavailable=false");

        // Every poll between the failure and the deadline must keep the widget
        // on the bundled helper; a single early flip would retry a dead binary.
        let early = 0;
        let polls = 0;
        for (let t = failedAt + 500; t < retryAt; t += 500) {
            polls += 1;
            if (CpuFreq.shouldRetrySystemHelper(true, true, t, retryAt)) early += 1;
        }
        check("retry.no-early-flip", early === 0, early + " of " + polls + " pre-deadline polls retried");

        // Once the deadline has passed, the widget is expected to retry and to
        // stay on the installed helper from then on.
        let retried = 0;
        for (let t = retryAt; t <= retryAt + 10000; t += 500) {
            if (CpuFreq.shouldRetrySystemHelper(true, true, t, retryAt)) retried += 1;
        }
        check("retry.sticks-after-expiry", retried === 21, retried + " post-deadline polls retried");

        for (let i = 0; i < results.length; ++i) console.log("HARNESS " + results[i]);
        console.log("HARNESS_CASES=" + results.length + " FAILURES=" + failures);
        console.log(failures === 0 ? "HARNESS_RESULT=PASS" : "HARNESS_RESULT=FAIL");
        Qt.exit(failures === 0 ? 0 : 1);
    }
}
