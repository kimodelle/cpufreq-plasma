import QtQuick

Item {
    id: harness
    width: 700
    height: 900
    property var pageComponent: null
    property var page: null
    property var informationComponent: null
    property var informationPage: null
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

    function check(name, actual, expected) {
        const ok = String(actual) === String(expected);
        if (!ok) failures += 1;
        results.push((ok ? "PASS " : "FAIL ") + name + " actual=" + actual + " expected=" + expected);
    }

    Component.onCompleted: {
        pageComponent = Qt.createComponent("../../contents/ui/configGeneral.qml");
        if (!pageComponent || pageComponent.status !== Component.Ready) {
            console.log("HARNESS_ERROR=" + (pageComponent ? pageComponent.errorString() : "component-null"));
            Qt.exit(1);
            return;
        }
        page = pageComponent.createObject(harness, {
            width: 700,
            height: 900,
            cfg_showScrollbar: true,
            cfg_showSystemLoad: true
        });
        if (!page) {
            console.log("HARNESS_ERROR=createObject-null");
            Qt.exit(1);
            return;
        }
        informationComponent = Qt.createComponent("../../contents/ui/configInformation.qml");
        if (!informationComponent || informationComponent.status !== Component.Ready) {
            console.log("HARNESS_ERROR=information-" + (informationComponent ? informationComponent.errorString() : "component-null"));
            Qt.exit(1);
            return;
        }
        informationPage = informationComponent.createObject(harness, {
            width: 700,
            height: 900
        });
        if (!informationPage) {
            console.log("HARNESS_ERROR=information-createObject-null");
            Qt.exit(1);
            return;
        }
        Qt.callLater(runChecks);
    }

    function runChecks() {
        const scrollbar = findByName(page, "showScrollbarCheckbox");
        const load = findByName(page, "showSystemLoadCheckbox");
        const padding = findByName(page, "panelSidePaddingSpinBox");
        check("general.scrollbar.exists", scrollbar !== null, true);
        check("general.load.exists", load !== null, true);
        check("general.padding.exists", padding !== null, true);
        check("general.width.removed", findByName(page, "compactWidthSpinBox") === null, true);
        if (!scrollbar || !load || !padding) {
            finish();
            return;
        }
        check("general.scrollbar.text", scrollbar.text, "Show scrollbar");
        check("general.load.text", load.text, "Show system load (1/5/15 min)");
        check("general.padding.default", padding.value, 0);
        check("general.scrollbar.default", scrollbar.checked, true);
        check("general.load.default", load.checked, true);
        page.cfg_showScrollbar = false;
        page.cfg_showSystemLoad = false;
        page.cfg_panelSidePadding = 0;
        check("general.scrollbar.off", scrollbar.checked, false);
        check("general.load.off", load.checked, false);
        check("general.padding.off", padding.value, 0);
        page.cfg_showScrollbar = true;
        page.cfg_showSystemLoad = true;
        page.cfg_panelSidePadding = 12;
        check("general.scrollbar.on", scrollbar.checked, true);
        check("general.load.on", load.checked, true);
        check("general.padding.on", padding.value, 12);
        const informationTitle = findByName(informationPage, "informationTitle");
        const sidePaddingLabel = findByName(informationPage, "panelSidePaddingLabel");
        const sidePaddingInfo = findByName(informationPage, "panelSidePaddingInformation");
        check("information.page.exists", informationPage !== null, true);
        check("information.title.exists", informationTitle !== null, true);
        check("information.sidePaddingLabel.exists", sidePaddingLabel !== null, true);
        check("information.sidePaddingLabel.text", sidePaddingLabel ? sidePaddingLabel.text : "missing", "Dock icon side padding");
        check("information.sidePaddingInfo.exists", sidePaddingInfo !== null, true);
        check("information.sidePaddingInfo.mentionsManualFix", sidePaddingInfo ? sidePaddingInfo.text.indexOf("manual user fix") >= 0 : "missing", true);
        if (informationTitle) {
            check("information.title.text", informationTitle.text, "Information");
        }
        finish();
    }

    function finish() {
        for (let i = 0; i < results.length; ++i) console.log("HARNESS " + results[i]);
        console.log("HARNESS_CASES=" + results.length + " FAILURES=" + failures);
        console.log(failures === 0 ? "HARNESS_RESULT=PASS" : "HARNESS_RESULT=FAIL");
        Qt.exit(failures === 0 ? 0 : 1);
    }
}
