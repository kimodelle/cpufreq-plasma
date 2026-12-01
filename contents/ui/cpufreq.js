// Helpers shared by the plasmoid QML files. No QML types are imported here so
// the file can also be exercised from qml6 during development.

function shellQuote(value) {
    const s = String(value === undefined || value === null ? "" : value);
    return "'" + s.replace(/'/g, "'\\''") + "'";
}

function parseJson(text) {
    if (!text) {
        return null;
    }
    const trimmed = String(text).trim();
    const start = trimmed.indexOf("{");
    if (start < 0) {
        return null;
    }
    try {
        return JSON.parse(trimmed.substring(start));
    } catch (e) {
        return null;
    }
}

function parseState(text) {
    const state = parseJson(text);
    return state && state.ok ? state : null;
}

function toKhz(value, unit) {
    const v = Number(value) || 0;
    if (!(v > 0)) {
        return 0;
    }
    if (typeof unit === "number") {
        // KSysGuard::Unit encodes frequency units as 300 + power of 1000
        // (300 Hz, 301 kHz, 302 MHz, 303 GHz).
        if (unit >= 300) {
            const scale = unit - 300;
            if (scale === 3) {
                return v * 1000000;
            }
            if (scale === 2) {
                return v * 1000;
            }
            if (scale === 1) {
                return v;
            }
            if (scale === 0) {
                return v / 1000;
            }
        }
        // Legacy enum order: 17 Hz, 18 kHz, 19 MHz, 20 GHz.
        if (unit === 20) {
            return v * 1000000;
        }
        if (unit === 19) {
            return v * 1000;
        }
        if (unit === 18) {
            return v;
        }
        if (unit === 17) {
            return v / 1000;
        }
        return v > 0 && v < 10000 ? v * 1000 : v;
    }
    const u = String(unit || "").toLowerCase();
    if (u.indexOf("ghz") === 0) {
        return v * 1000000;
    }
    if (u.indexOf("mhz") === 0) {
        return v * 1000;
    }
    if (u.indexOf("khz") === 0) {
        return v;
    }
    if (u === "hz") {
        return v / 1000;
    }
    if (u === "") {
        return 0;
    }
    // Unlabelled sensor values are usually kHz on Linux; small values are MHz.
    return v > 0 && v < 10000 ? v * 1000 : v;
}

function formatFreq(khz, showUnits) {
    const v = Number(khz) || 0;
    if (v <= 0) {
        return "—";
    }
    if (v >= 1000000) {
        return (v / 1000000).toFixed(2) + (showUnits ? " GHz" : "");
    }
    return Math.round(v / 1000) + (showUnits ? " MHz" : "");
}

function formatFreqShort(khz) {
    const v = Number(khz) || 0;
    if (v <= 0) {
        return "—";
    }
    if (v >= 1000000) {
        return (v / 1000000).toFixed(1) + "G";
    }
    return Math.round(v / 1000) + "M";
}

function parseList(raw) {
    return String(raw || "").split(/[\s,]+/).filter((entry) => entry.length > 0);
}

function parseNumberList(raw) {
    return parseList(raw)
        .map((entry) => Number(entry))
        .filter((entry) => Number.isFinite(entry) && entry > 0);
}

function thresholdValue(value, fallback) {
    const number = Number(value);
    return Number.isFinite(number) ? number : fallback;
}

// QML owns the translation context. Accept its i18n function explicitly so
// strings assembled here (tooltips and status rows) use the same catalog as
// the QML UI. Without a translator, return the English source text so the
// headless JavaScript tests remain independent of Plasma.
function formatMessage(message, ...args) {
    let output = String(message);
    for (let i = 0; i < args.length; ++i) {
        output = output.replace("%" + (i + 1), String(args[i]));
    }
    return output;
}

function translatorFor(translate) {
    return function (message, ...args) {
        return typeof translate === "function" ? translate(message, ...args) : formatMessage(message, ...args);
    };
}

function statusLevel(state, warningThreshold, criticalThreshold) {
    if (!state) {
        return 0;
    }
    let level = 0;
    const load = state.load ? Number(state.load.percent) || 0 : 0;
    // A configured threshold of 0 is valid; only missing/invalid values use
    // the historical defaults.
    const warning = thresholdValue(warningThreshold, 70);
    const critical = thresholdValue(criticalThreshold, 90);
    if (load >= critical) {
        level = 2;
    } else if (load >= warning) {
        level = 1;
    }
    if (state.throttle && (Number(state.throttle.core) > 0 || Number(state.throttle.package) > 0)) {
        level = Math.max(level, 1);
    }
    if (state.irqbalance) {
        level = Math.max(level, 1);
    }
    if (state.governorMixed) {
        level = Math.max(level, 1);
    }
    return level;
}

function statusMessages(state, warningThreshold, criticalThreshold, translate) {
    if (!state) {
        return [];
    }
    const tr = translatorFor(translate);
    const messages = [];
    const load = state.load ? Number(state.load.percent) || 0 : 0;
    const warning = thresholdValue(warningThreshold, 70);
    const critical = thresholdValue(criticalThreshold, 90);
    if (load >= critical) {
        messages.push(tr("System overload: load at %1%", load));
    } else if (load >= warning) {
        messages.push(tr("System busy: load at %1%", load));
    }
    if (state.throttle && Number(state.throttle.core) > 0) {
        messages.push(tr("CPU throttled: %1 lost cycles", Number(state.throttle.core)));
    }
    if (state.irqbalance) {
        messages.push(tr("irqbalance is running and may disturb core hotplug"));
    }
    if (state.governorMixed) {
        messages.push(tr("Cores use different governors (mixed mode)"));
    }
    return messages;
}

function effectiveFrequencies(state, sensorFreqs) {
    const cores = (state && state.cores) || [];
    const out = [];
    for (let i = 0; i < cores.length; ++i) {
        const sensor = sensorFreqs ? Number(sensorFreqs[i]) || 0 : 0;
        out.push(sensor > 0 ? sensor : Number(cores[i].freq) || 0);
    }
    return out;
}

function maxFrequency(frequencies) {
    let max = 0;
    for (let i = 0; i < frequencies.length; ++i) {
        if (frequencies[i] > max) {
            max = frequencies[i];
        }
    }
    return max;
}

function averageFrequency(frequencies) {
    let sum = 0;
    let count = 0;
    for (let i = 0; i < frequencies.length; ++i) {
        if (frequencies[i] > 0) {
            sum += frequencies[i];
            count += 1;
        }
    }
    return count > 0 ? Math.round(sum / count) : 0;
}

function parseProfiles(raw) {
    if (!raw) {
        return [];
    }
    try {
        const parsed = JSON.parse(raw);
        return Array.isArray(parsed) ? parsed : [];
    } catch (e) {
        return [];
    }
}

function serializeProfiles(profiles) {
    return JSON.stringify(profiles || []);
}

function parsePowerOverride(raw) {
    if (!raw) {
        return null;
    }
    const parsed = parseJson(raw);
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
        return null;
    }
    if (parsed.hasPlugged !== true && parsed.hasBattery !== true) {
        return null;
    }
    return {
        hasBattery: Boolean(parsed.hasBattery),
        hasPlugged: Boolean(parsed.hasPlugged),
        plugged: Boolean(parsed.plugged),
        percent: Number.isFinite(Number(parsed.percent)) ? Number(parsed.percent) : -1,
        source: "injected"
    };
}

function autoSwitchAction(configuration, power) {
    if (!configuration || !power || !configuration.autoswitchEnabled) {
        return null;
    }
    const percent = Number(power.percent);
    const threshold = Number(configuration.batteryThreshold);
    const onBattery = !Boolean(power.plugged) && (!(percent >= 0) || percent <= threshold);
    const profileName = onBattery ? configuration.batteryProfile : configuration.acProfile;
    if (!profileName) {
        return null;
    }
    return {
        onBattery: onBattery,
        profileName: String(profileName),
        marker: (onBattery ? "battery:" : "ac:") + String(profileName)
    };
}

function findProfile(profiles, name) {
    const list = profiles || [];
    for (let i = 0; i < list.length; ++i) {
        if (list[i].name === name) {
            return list[i];
        }
    }
    return null;
}

function upsertProfile(profiles, profile) {
    const list = (profiles || []).slice();
    for (let i = 0; i < list.length; ++i) {
        if (list[i].name === profile.name) {
            list[i] = profile;
            return list;
        }
    }
    list.push(profile);
    return list;
}

function removeProfile(profiles, name) {
    return (profiles || []).filter((profile) => profile.name !== name);
}

function profileFromState(name, state) {
    const cores = (state && state.cores) || [];
    const online = [];
    for (let i = 0; i < cores.length; ++i) {
        if (cores[i].online) {
            online.push(cores[i].id);
        }
    }
    return {
        name: String(name),
        governor: state && state.governor && state.governor !== "mixed" ? state.governor : "",
        boost: state && state.boost && state.boost.supported ? Boolean(state.boost.enabled) : null,
        minFreq: state && state.limits ? Number(state.limits.min) || 0 : 0,
        maxFreq: state && state.limits ? Number(state.limits.max) || 0 : 0,
        coresOnline: online
    };
}

function profileSummary(profile) {
    if (!profile) {
        return "";
    }
    const parts = [];
    if (profile.governor) {
        parts.push(profile.governor);
    }
    if (Number(profile.minFreq) > 0) {
        parts.push("min " + formatFreq(profile.minFreq, true));
    }
    if (Number(profile.maxFreq) > 0) {
        parts.push("max " + formatFreq(profile.maxFreq, true));
    }
    if (profile.boost === true) {
        parts.push("boost on");
    } else if (profile.boost === false) {
        parts.push("boost off");
    }
    return parts.join(", ");
}

function buildApplyArguments(profile, state) {
    const args = [];
    if (!profile) {
        return args;
    }
    if (profile.governor) {
        args.push("--governor=" + String(profile.governor).replace(/[^a-z0-9_]/gi, ""));
    }
    if (Number(profile.minFreq) > 0) {
        args.push("--frequency-min=" + Math.round(Number(profile.minFreq)));
    }
    if (Number(profile.maxFreq) > 0) {
        args.push("--frequency-max=" + Math.round(Number(profile.maxFreq)));
    }
    if (profile.boost === true || profile.boost === false) {
        args.push("--boost=" + (profile.boost ? "1" : "0"));
    }
    const cores = (state && state.cores) || [];
    const desired = Array.isArray(profile.coresOnline) ? profile.coresOnline.map(Number) : null;
    if (desired) {
        for (let i = 0; i < cores.length; ++i) {
            const core = cores[i];
            if (!core.hasOnline) {
                continue;
            }
            const wantOnline = desired.indexOf(Number(core.id)) !== -1;
            if (wantOnline !== Boolean(core.online)) {
                args.push("--core=" + Number(core.id) + ":" + (wantOnline ? "on" : "off"));
            }
        }
    }
    return args;
}

function loadAverages(state) {
    if (!state || !state.load) {
        return "0.00 0.00 0.00";
    }
    const values = [state.load.load1, state.load.load5, state.load.load15];
    if (values.every((value) => value !== undefined && value !== null && String(value).trim() !== "")) {
        return values.map((value) => String(value).trim()).join(" ");
    }
    return String(state.load.loadavg || "0.00");
}


// The first release used 8 px as the default panel side padding. Saved applet
// configs keep that value even after the schema default changes, so migrate it
// once. Until the migration is written, effectivePanelSidePadding() also treats
// the stale value as zero so the widget is narrow immediately after a reload.
function effectivePanelSidePadding(configuration) {
    const config = configuration || {};
    const padding = Math.max(0, Number(config.panelSidePadding) || 0);
    const version = Number(config.settingsVersion) || 0;
    return version < 2 && padding === 8 ? 0 : padding;
}

function migratePanelSettings(configuration) {
    const config = configuration || {};
    const version = Number(config.settingsVersion) || 0;
    if (version >= 2) {
        return false;
    }
    if (version < 2 && Number(config.panelSidePadding) === 8) {
        config.panelSidePadding = 0;
    }
    // Plasma stored the user's previous popup size in popupWidth/popupHeight.
    // Clear the stale size so AppletPopup falls back to the compact QML
    // Layout.preferredWidth/Height instead of forcing 1224 px on first open.
    // Version 2 catches configs that were already marked version 1 by the
    // earlier panel-padding migration.
    if (Number(config.popupWidth) > 0) {
        config.popupWidth = 0;
    }
    if (Number(config.popupHeight) > 0) {
        config.popupHeight = 0;
    }
    config.settingsVersion = 2;
    return true;
}

function tooltipTitle(configuration, fallback = "CPU Frequency") {
    const config = configuration || {};
    return config.showLabel && String(config.labelText || "") !== ""
        ? String(config.labelText)
        : String(fallback);
}

function tooltipText(state, frequencies, warningThreshold, criticalThreshold, options = {}) {
    if (!state) {
        return "";
    }
    const opts = options && typeof options === "object" ? options : {};
    const tr = translatorFor(opts.translate);
    const showSystemLoad = opts.showSystemLoad !== false;
    const showFrequency = opts.showFrequency !== false;
    const showGovernor = opts.showGovernor !== false;
    const lines = [];
    lines.push(state.model + " (" + tr("%1 threads", state.coreCount) + ")");
    let driverLine = tr("Driver: %1", state.driver);
    if (showGovernor) {
        const governor = state.governor === "mixed" ? tr("mixed") : (state.governor || "—");
        driverLine += "  •  " + tr("Governor: %1", governor);
    }
    lines.push(driverLine);
    if (showFrequency) {
        lines.push(tr("Average %1", formatFreq(averageFrequency(frequencies), true))
            + "  •  " + tr("Maximum %1", formatFreq(maxFrequency(frequencies), true)));
        if (state.limits) {
            lines.push(tr("Limits %1 – %2", formatFreq(state.limits.min, true), formatFreq(state.limits.max, true)));
        }
    }
    if (state.load && showSystemLoad) {
        lines.push(tr("Load average: %1  •  %2% of online cores", loadAverages(state), state.load.percent));
    }
    const messages = statusMessages(state, warningThreshold, criticalThreshold, opts.translate);
    for (let i = 0; i < messages.length; ++i) {
        lines.push("• " + messages[i]);
    }
    return lines.join("\n");
}

// The privileged helper can be removed from under a running widget (an OS
// update replacing /usr, for example). After a failed read the widget falls
// back to the bundled helper and only tries the installed one again once this
// cool-down has expired, so a broken binary is not retried every refresh.
function systemHelperRetryInterval() {
    return 30000;
}

function shouldRetrySystemHelper(unavailable, helperReady, now, retryAt) {
    return unavailable === true && helperReady === true && Number(now) >= Number(retryAt);
}
