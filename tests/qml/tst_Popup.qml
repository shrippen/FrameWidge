import QtQuick
import QtTest

import "../../package/contents/ui" as UI
import "../../package/contents/ui/js/Api.js" as Api
import "../../package/contents/ui/Kante"
import "MockBus.js" as MockBus

// The whole popup against the mock backend, with main.qml's settings store.
// `root` and `plasmoid` stand in for what main.qml provides.
Item {
    id: root
    width: 460
    height: 700

    property bool mockRunning: false
    property bool serviceReady: true
    property bool serviceOnline: true
    property bool cliPresent: true
    property bool serviceCurrent: true
    property bool expanded: true
    property string serviceVersion: "mock"
    property var thermalData: ({ temps: { "cpu@4c": 55 }, fans: [{ name: "APU Fan", rpm: 2200 }] })
    property var powerData: null
    property real cpuTemp: 55
    property int fanRpm: 2200
    property int batterySoc: 78
    property string toolTipMainText: ""
    property string toolTipSubText: ""
    property alias configData: serviceConfig.values
    property alias saveError: serviceConfig.saveError

    readonly property QtObject updateCheck: QtObject {
        property bool available: false
        property string latestVersion: "1.5"
        property string latestUrl: "https://example.org"
        function dismiss() { available = false; }
    }

    UI.ServiceConfig { id: serviceConfig }
    readonly property QtObject activityPresets: UI.ActivityPresets {}

    function saveConfig(patch, callback) { serviceConfig.save(patch, callback); }
    function setPowerProfile(name, callback) {}
    function startFullCharge() { root.fullChargeCalls.push("start"); }
    function cancelFullCharge() { root.fullChargeCalls.push("cancel"); }
    property var fullChargeCalls: []

    function i18nc(context, text, arg) { return text.replace("%1", arg); }

    // Plasma injects i18n().
    function i18n(text) {
        for (var i = 1; i < arguments.length; i++) {
            text = text.replace("%" + i, arguments[i]);
        }
        return text;
    }

    QtObject {
        id: plasmoid
        property QtObject configuration: QtObject {
            property string fanCurvePresetsJson: "[]"
            property var hiddenSensors: []
            property int historyMinutes: 5
            property int lastTab: 0
            property string compactDisplay: "icon"
            property bool compactShowIcon: false
            property int compactOverlayScale: 100
            property string compactOverlayBands: ""
        }
    }

    Component { id: popupComponent; UI.FullRepresentation { width: 460; height: 700 } }

    Component { id: trayComponent; UI.CompactRepresentation { width: 32; height: 32 } }

    TestCase {
        name: "Popup"
        when: windowShown
        property var popup: null

        function initTestCase() {
            var answered = false;
            MockBus.call("Requests", function(ok) { root.mockRunning = ok; answered = true; });
            tryVerify(function() { return answered; }, 3000);
        }

        function init() {
            if (!root.mockRunning) skip("mock backend not running; run via tests/run_unit_tests.sh");
            var done = false;
            MockBus.call("Reset", function() { done = true; });
            tryVerify(function() { return done; }, 2000);

            KanteStyle.kind = 0;
            root.saveError = "";
            root.cpuTemp = 55;
            plasmoid.configuration.compactOverlayBands = "";
            plasmoid.configuration.lastTab = 0;
            root.thermalData = { temps: { "cpu@4c": 55 }, fans: [{ name: "APU Fan", rpm: 2200 }] };
            serviceConfig.json = "";
            popup = createTemporaryObject(popupComponent, root);
            serviceConfig.load();
            tryVerify(function() { return fanPage().configLoaded; }, 2000);
        }

        function delaySaves(ms) {
            var done = false;
            MockBus.delaySaves(ms, function() { done = true; });
            tryVerify(function() { return done; }, 2000);
        }

        // Dragging on while the last change is being saved: the answer to that one
        // must not put its value back on the page.
        function test_fanEdit_survivesAnswerToTheLastOne() {
            delaySaves(200);
            var page = fanPage();
            page.fanMode = "manual";
            page.manualDutyPct = 60;
            page.applyMode();

            wait(100);
            page.manualDutyPct = 70;
            page.scheduleApply();

            wait(1000);
            compare(page.manualDutyPct, 70);
            compare(root.configData.fan.manual.duty_pct, 70);
        }

        function test_batteryEdits_surviveAnswerToTheLastOne() {
            delaySaves(200);
            var page = batteryPage();
            page.clEnabled = true;
            page.clValue = 60;
            page.applyChargeLimit();

            wait(100);
            page.clValue = 70;
            page.scheduleChargeLimitApply();
            page.rateEnabled = true;
            page.rateC = 0.5;
            page.scheduleRateLimitApply();

            wait(1000);
            compare(page.clValue, 70);
            compare(root.configData.battery.charge_limit_max_pct.value, 70);
            compare(root.configData.battery.charge_rate_c, { enabled: true, value: 0.5 });
        }

        // The page with the fan settings, among the popup's items.
        function fanPage() {
            return findItem(popup, function(item) { return item.manualDutyPct !== undefined; });
        }

        function sensorsPage() {
            return findItem(popup, function(item) { return item.telemetryPollMs !== undefined; });
        }

        function batteryPage() {
            return findItem(popup, function(item) { return item.clValue !== undefined; });
        }

        function findItem(item, matches) {
            if (matches(item)) return item;
            for (var i = 0; i < item.children.length; i++) {
                var found = findItem(item.children[i], matches);
                if (found) return found;
            }
            return null;
        }

        function rejectSaves(message) {
            var done = false;
            MockBus.rejectSaves(message, function() { done = true; });
            tryVerify(function() { return done; }, 2000);
        }

        // The Kante title is wider than the platform's: it was cut to "FRAME…".
        function test_kanteTitleIsWhole() {
            var heading = findItem(popup, function(item) { return item.pageTitle === true; });
            for (var kind = 1; kind <= 2; kind++) {
                KanteStyle.kind = kind;
                waitForRendering(popup);
                var drawn = findItem(heading, function(item) { return item.truncated !== undefined && item.visible && item !== heading; });
                verify(!drawn.truncated, "style " + kind + ": " + drawn.width + " of " + drawn.implicitWidth);
            }
        }

        // One temperature, one color: tray number, tray dot, popup header.
        function test_temperatureHasOneColor() {
            var tray = createTemporaryObject(trayComponent, root);
            var dot = findChild(popup, "tempDot");
            plasmoid.configuration.compactDisplay = "temp";

            root.cpuTemp = 82;
            tryCompare(dot, "color", tray.overlayTextColor, 1000);
            compare(tray.statusDotColor, tray.overlayTextColor);

            plasmoid.configuration.compactOverlayBands = JSON.stringify({ temp: [{ upTo: 90, color: "#123456" }, { upTo: null, color: "negative" }] });
            compare(tray.overlayTextColor, Qt.color("#123456"));
            tryCompare(dot, "color", Qt.color("#123456"), 1000);
            compare(tray.statusDotColor, Qt.color("#123456"));
            plasmoid.configuration.compactDisplay = "icon";
        }

        // One sensor, one color: the line on the Sensors page and the
        // marker on the fan curve.
        function test_sensorHasOneColorOnBothPages() {
            root.thermalData = { temps: { "cpu@4c": 55, "cpu_f75303@4d": 48 }, fans: [] };
            var sensors = findItem(popup, function(item) { return item.windowSeconds !== undefined; });
            fanPage().selectedSensors = ["cpu@4c", "cpu_f75303@4d"];

            var markers = fanPage().curveLiveMarkers;
            compare(markers.length, 2);
            compare(markers[0].color, sensors.sensorColor("cpu@4c"));
            compare(markers[1].color, sensors.sensorColor("cpu_f75303@4d"));
        }

        function test_lastTab_isShownAgain() {
            showTab(2);
            compare(plasmoid.configuration.lastTab, 2);
            compare(createTemporaryObject(popupComponent, root).currentTab, 2);
        }

        function test_lastTab_outOfRangeShowsTheFirst_data() {
            return [{ tag: "past the end", stored: 9 }, { tag: "negative", stored: -1 }];
        }

        function test_lastTab_outOfRangeShowsTheFirst(row) {
            plasmoid.configuration.lastTab = row.stored;
            compare(createTemporaryObject(popupComponent, root).currentTab, 0);
        }

        // The marker on the fan curve and the box on the fan page say "CPU".
        function test_sensorsHaveReadableNames() {
            root.thermalData = { temps: { "cpu@4c": 55 }, fans: [] };
            fanPage().selectedSensors = ["cpu@4c"];
            compare(fanPage().curveLiveMarkers[0].label, "CPU");

            var box = findItem(popup, function(item) { return item.text === "CPU" && item.checked !== undefined; });
            verify(box, "the sensor's check box on the fan page");
        }

        function test_refusedChange_showsHintAndRealValue() {
            var hint = findChild(popup, "saveErrorHint");
            compare(hint.visible, false);

            rejectSaves("not authorized");
            fanPage().fanMode = "manual";
            fanPage().applyMode();

            tryCompare(hint, "visible", true, 2000, "a refused change must be reported");
            verify(hint.text.indexOf("not authorized") >= 0, hint.text);
            tryCompare(fanPage(), "fanMode", "disabled", 2000, "the page shows what the service has");
        }

        // The service sends null for "no threshold".
        function test_refusedThreshold_goesBackToNone() {
            var field = findChild(popup, "socThresholdField");
            batteryPage().rateEnabled = true;
            rejectSaves("not authorized");
            batteryPage().socThresholdPct = 80;
            compare(field.value, 80);
            batteryPage().applyRateLimit();

            tryCompare(root, "saveError", "not authorized", 2000);
            tryCompare(field, "value", 0, 2000, "the field must not keep the refused value");
        }

        // A missing key keeps the old value on the service: clearing must send null.
        function test_clearedThreshold_isClearedOnTheService() {
            batteryPage().rateEnabled = true;
            batteryPage().socThresholdPct = 80;
            batteryPage().applyRateLimit();
            tryVerify(function() { return root.configData.battery.charge_rate_soc_threshold_pct === 80; }, 2000);

            findChild(popup, "socThresholdClear").clicked();
            tryVerify(function() { return root.configData.battery.charge_rate_soc_threshold_pct === null; }, 2000,
                      "the service must drop the threshold");
        }

        // A Framework 13 AMD has four sensors with long names; a row past the
        // popup's edge widens the whole page and cuts it off.
        function test_longSensorNames_stayInThePopup_data() {
            return [{ tag: "sensors", tab: 0, find: sensorsPage }, { tag: "fan", tab: 1, find: fanPage }];
        }

        function test_longSensorNames_stayInThePopup(row) {
            var before = root.thermalData;
            root.thermalData = { temps: { "cpu@4c": 55, "cpu_f75303@4d": 50, "ddr_f75303@4d": 45, "local_f75303@4d": 40 },
                                 fans: [{ name: "APU Fan", rpm: 2200 }] };
            popup.currentTab = row.tab;
            root.saveConfig({ fan: { mode: "curve" } });
            tryCompare(fanPage(), "fanMode", "curve", 2000);
            wait(200); // the page lays itself out anew
            var page = row.find();
            verify(page.implicitWidth <= popup.fixedWidth, "needs " + page.implicitWidth + ", has " + popup.fixedWidth);
            root.thermalData = before;
        }

        // Long names elide; the page keeps the popup's width.
        function test_longProfileName_staysInThePopup() {
            var name = "A very long profile name that would never fit into one line of the popup";
            root.saveConfig({ profiles: [{ name: name, fan: { mode: "disabled" } }] });
            popup.currentTab = 2;
            var page = findItem(popup, function(item) { return item.activeIndex !== undefined; });
            tryVerify(function() { return page.profiles && page.profiles.length === 1; }, 2000);
            wait(200);
            verify(page.implicitWidth <= popup.fixedWidth, "needs " + page.implicitWidth + ", has " + popup.fixedWidth);
        }

        // framework-control stored 0 for a limit never set.
        function test_unsetLimits_showTheMaximum() {
            serviceConfig.save({ battery: { charge_limit_max_pct: { enabled: false, value: 0 }, charge_rate_c: { enabled: false, value: 0 } } });
            tryVerify(function() { return serviceConfig.values.battery.charge_rate_c !== null; }, 2000);
            compare(batteryPage().clValue, 100);
            compare(batteryPage().rateC, 1.0);
        }

        function showTab(index) {
            findItem(popup, function(item) { return item.setCurrentIndex !== undefined && item.contentModel !== undefined; }).currentIndex = index;
        }

        // On the charger at 78 %, limit 80 %; `running`: undefined as from an older service.
        function showBattery(running) {
            root.powerData = { battery: { percentage: 78, ac_present: true, full_charge: running } };
            batteryPage().clEnabled = true;
            batteryPage().clValue = 80;
        }

        function test_fullCharge_startsAndCancels() {
            showTab(3);
            var button = findChild(popup, "fullChargeButton");
            root.fullChargeCalls = [];

            showBattery(false);
            tryCompare(button, "visible", true);
            compare(button.text, "Charge full once");
            button.clicked();

            showBattery(true);
            compare(button.text, "Cancel");
            button.clicked();
            compare(root.fullChargeCalls, ["start", "cancel"]);
            root.powerData = null;
        }

        function test_fullCharge_onlyWhereItWorks() {
            showTab(3);
            var button = findChild(popup, "fullChargeButton");

            showBattery(undefined);
            compare(button.visible, false, "older service");

            showBattery(false);
            tryCompare(button, "visible", true);
            root.powerData = { battery: { percentage: 78, ac_present: false, full_charge: false } };
            compare(button.enabled, false, "on battery");

            batteryPage().clEnabled = false;
            compare(button.visible, false, "no limit to lift");
            root.powerData = null;
        }

        function test_newVersion_showsHintUntilDismissed() {
            var hint = findChild(popup, "updateHint");
            compare(hint.visible, false);

            root.updateCheck.available = true;
            tryCompare(hint, "visible", true);
            verify(hint.text.indexOf("1.5") >= 0, hint.text);

            hint.actions[1].trigger();
            tryCompare(hint, "visible", false);
        }

        function test_savedChange_clearsTheHint() {
            root.saveError = "not authorized";
            fanPage().fanMode = "manual";
            fanPage().applyMode();
            tryCompare(root, "saveError", "", 2000);
            compare(fanPage().fanMode, "manual");
        }

        function test_dismissedHint_comesBackForTheNextRefusal() {
            var hint = findChild(popup, "saveErrorHint");
            rejectSaves("not authorized");
            fanPage().applyMode();
            tryCompare(hint, "visible", true, 2000);
            hint.actions[0].trigger();
            compare(hint.visible, false);

            fanPage().applyMode();
            tryCompare(hint, "visible", true, 2000);
        }
    }
}
