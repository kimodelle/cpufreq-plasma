import QtQuick
import QtQuick.Window
import org.kde.kirigami as Kirigami

Window {
    id: win
    width: 1700
    height: 700
    visible: true
    color: "transparent"

    property var fullComponent: null
    property var compactComponent: null
    property string renderDir: String(Qt.resolvedUrl("renders/")).replace(/^file:\/\//, "")
    property var queue: []
    property int queueIndex: 0
    property int saved: 0

    Item {
        id: stage
        anchors.fill: parent
    }

    function findChild(node, name) {
        if (!node) return null;
        if (node.objectName === name) return node;
        const kids = node.children || [];
        for (let i = 0; i < kids.length; ++i) {
            const found = findChild(kids[i], name);
            if (found) return found;
        }
        return null;
    }

    function compactConfig(padding, label, status) {
        return {
            showFrequency: true,
            showUnits: true,
            showGovernor: false,
            showLabel: label,
            labelText: "CPU",
            panelSidePadding: padding,
            // Intentional custom padding cases are post-migration; the stale
            // saved-config case below explicitly resets this to 0.
            settingsVersion: 2,
            useCustomColors: false,
            colorNormal: "#eff0f1",
            colorWarning: "#f67400",
            colorCritical: "#da4453"
        };
    }

    function fullState() {
        return {
            ok: true,
            model: "Intel(R) Xeon(R) CPU E5-2697 v2 @ 2.70GHz",
            driver: "intel_cpufreq",
            kernel: "7.2.15-artix1-1",
            coreCount: 10,
            governor: "schedutil",
            governorMixed: false,
            capabilities: { governor: true, limits: true, boost: true, cores: true, userspace: false },
            limits: { min: 1200000, max: 3500000, hardwareMin: 1200000, hardwareMax: 3500000 },
            boost: { supported: true, enabled: true },
            load: { percent: 6.2, loadavg: "1.73", load1: "1.73", load5: "1.71", load15: "1.74" },
            cores: [
                { id: 0, online: true, max: 3500000, freq: 1910000, hasOnline: true },
                { id: 1, online: true, max: 3500000, freq: 1910000, hasOnline: true },
                { id: 2, online: true, max: 3500000, freq: 1910000, hasOnline: true },
                { id: 3, online: true, max: 3500000, freq: 1910000, hasOnline: true },
                { id: 4, online: true, max: 3500000, freq: 1910000, hasOnline: true },
                { id: 5, online: true, max: 3500000, freq: 1910000, hasOnline: true },
                { id: 6, online: true, max: 3500000, freq: 1910000, hasOnline: true },
                { id: 7, online: true, max: 3500000, freq: 1910000, hasOnline: true },
                { id: 8, online: true, max: 3500000, freq: 1910000, hasOnline: true },
                { id: 9, online: true, max: 3500000, freq: 1910000, hasOnline: true }
            ],
            availableGovernors: "schedutil performance powersave",
            availableFrequencies: "1200000 1910000 2650000 3500000"
        };
    }

    function fullConfig() {
        return {
            showInactiveCores: true,
            showCoreBars: true,
            warningThreshold: 70,
            criticalThreshold: 90
        };
    }

    function enqueueFull(name, width) {
        queue.push({
            name: name,
            component: fullComponent,
            props: {
                width: width,
                height: 493,
                configuration: fullConfig(),
                state: fullState(),
                effectiveFreqs: [1910000,1910000,1910000,1910000,1910000,1910000,1910000,1910000,1910000,1910000],
                showScrollbar: true,
                showSystemLoad: true,
                helperInstalled: true,
                profilesJson: "[]"
            },
            kind: "popup"
        });
    }

    Component.onCompleted: {
        fullComponent = Qt.createComponent("../../contents/ui/FullRepresentation.qml");
        compactComponent = Qt.createComponent("../../contents/ui/CompactRepresentation.qml");
        if (fullComponent.status !== Component.Ready || compactComponent.status !== Component.Ready) {
            console.log("RENDER_ERROR=component-load " + (fullComponent.errorString() || "") + " " + (compactComponent.errorString() || ""));
            Qt.exit(1);
            return;
        }
        enqueueFull("popup-default", Math.round(Kirigami.Units.gridUnit * 40));
        enqueueFull("popup-min", Math.round(Kirigami.Units.gridUnit * 24));
        enqueueFull("popup-wide", Math.round(Kirigami.Units.gridUnit * 84));
        for (let padding = 0; padding <= 12; padding += 4) {
            for (let label = 0; label <= 1; ++label) {
                for (let status = 0; status <= 1; ++status) {
                    const name = "compact-p" + padding + "-label" + label + "-status" + status;
                    queue.push({
                        name: name,
                        component: compactComponent,
                        props: {
                            configuration: compactConfig(padding, label === 1, status),
                            state: ({ governor: "" }),
                            effectiveFreqs: [2000000, 3000000],
                            statusLevel: status,
                            textScale: 1.0
                        },
                        kind: "compact",
                        padding: padding
                    });
                }
            }
        }
        // Reproduce an already-saved applet from the previous release: the
        // persisted 8 px padding has no settingsVersion yet. The effective
        // padding must be 0 and the width must hug the frequency text.
        const staleConfig = compactConfig(8, false, false);
        staleConfig.settingsVersion = 0;
        queue.push({
            name: "compact-stale8-effective0",
            component: compactComponent,
            props: {
                configuration: staleConfig,
                state: ({ governor: "" }),
                effectiveFreqs: [2000000, 3000000],
                statusLevel: 0,
                textScale: 1.0
            },
            kind: "compact",
            padding: 0
        });
        Qt.callLater(next);
    }

    function next() {
        if (queueIndex >= queue.length) {
            console.log("RENDER_DONE saved=" + saved + " total=" + queue.length);
            Qt.exit(0);
            return;
        }
        const job = queue[queueIndex++];
        const item = job.component.createObject(stage, job.props);
        if (!item) {
            console.log("RENDER_ERROR=create " + job.name);
            Qt.exit(1);
            return;
        }
        if (job.kind === "compact") {
            item.width = item.implicitWidth;
            item.height = item.implicitHeight;
        }
        Qt.callLater(function() {
            const layout = findChild(item, job.kind === "compact" ? "compactLayout" : "popupColumnLayout");
            const column = findChild(item, "popupContentColumn");
            const scrollbar = findChild(item, "popupScrollBar");
            console.log("RENDER_META " + job.name
                + " kind=" + job.kind
                + " width=" + item.width
                + " height=" + item.height
                + " implicitWidth=" + item.implicitWidth
                + " padding=" + (job.padding === undefined ? "" : job.padding)
                + " contentWidth=" + (layout ? layout.implicitWidth : "missing")
                + " inset=" + (item.contentWidthInset === undefined ? "" : item.contentWidthInset)
                + " scrollVisible=" + (scrollbar ? scrollbar.visible : "")
                + " explicitWidth=" + (job.explicitWidth ? "1" : "0"));
            item.grabToImage(function(result) {
                const ok = result.saveToFile(renderDir + job.name + ".png");
                console.log("RENDER_SAVED " + job.name + " ok=" + ok + " imageWidth=" + (result.width || ""));
                if (ok) saved += 1;
                item.destroy();
                Qt.callLater(next);
            }, Qt.size(Math.max(1, Math.ceil(item.width)), Math.max(1, Math.ceil(item.height))));
        });
    }
}
