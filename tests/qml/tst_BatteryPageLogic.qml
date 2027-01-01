import QtQuick
import QtTest
import org.kde.kirigami as Kirigami

import "../../package/contents/ui" as UI
import "../../package/contents/ui/Kante"

Item {
    id: root

    property var powerData: null
    property var configData: null

    property var savedPatches: []
    function saveConfig(patch, callback) {
        savedPatches.push(patch);
        if (callback) callback(true);
    }

    function i18n(text) {
        for (var i = 1; i < arguments.length; i++) {
            text = text.replace("%" + i, arguments[i]);
        }
        return text;
    }

    Component { id: batteryPageComponent; UI.BatteryPage {} }

    TestCase {
        name: "BatteryPageLogic"
        property var batteryPage: null

        function init() {
            root.savedPatches = [];
            root.configData = null;
            batteryPage = createTemporaryObject(batteryPageComponent, root);
        }

        // Every text on the page.
        function texts(item, found) {
            if (typeof item.text === "string") found.push(item.text);
            for (var i = 0; i < item.children.length; i++) texts(item.children[i], found);
            return found;
        }

        function shows(battery, text) {
            root.powerData = { battery: battery };
            var all = texts(batteryPage, []);
            verify(all.indexOf(text) >= 0, "'" + text + "' not among " + JSON.stringify(all));
        }

        function test_idleOnAc_saysWhy() {
            var idle = { ac_present: true, charging: false, discharging: false, percentage: 80,
                         charge_limit_max_pct: 80, present_rate_ma: 0, present_voltage_mv: 15000 };
            shows(idle, "Not charging, limit reached");
            shows(Object.assign({}, idle, { percentage: 100, charge_limit_max_pct: 100 }), "Full");
            shows(Object.assign({}, idle, { percentage: 50 }), "Not charging");
        }

        function test_dischargingOnAc_isNegative() {
            shows({ ac_present: true, charging: false, discharging: true, percentage: 50,
                    present_rate_ma: 1000, present_voltage_mv: 15000 }, "-15.00 W");
        }

        function test_timeLeft_onlyWhileCurrentFlows() {
            var battery = { ac_present: false, charging: false, discharging: true, percentage: 50, charge_limit_max_pct: 80,
                            remaining_capacity_mah: 2000, last_full_charge_capacity_mah: 4000,
                            present_rate_ma: 800, present_voltage_mv: 15000 };
            shows(battery, "about 2 h 30 min");
            compare(findChild(batteryPage, "timeLeft").Kirigami.FormData.label, "Empty in:");

            shows(Object.assign({}, battery, { charging: true, discharging: false }), "about 1 h 30 min");
            compare(findChild(batteryPage, "timeLeft").Kirigami.FormData.label, "80% in:");

            shows(Object.assign({}, battery, { remaining_capacity_mah: 1600 }), "about 2 h");

            root.powerData = { battery: Object.assign({}, battery, { discharging: false }) };
            verify(!findChild(batteryPage, "timeLeft").visible);
        }

        // The service sends null for what it cannot read.
        function test_nullFields_showDashes() {
            root.powerData = { battery: { ac_present: null, charging: null, discharging: null, percentage: null,
                                          present_rate_ma: null, present_voltage_mv: null, cycle_count: null,
                                          charge_limit_max_pct: null } };
            var all = texts(batteryPage, []);
            ["null%", "-0.00 W", "On battery"].forEach(function(wrong) {
                verify(all.indexOf(wrong) < 0, wrong);
            });
            compare(all.filter(function(t) { return t === "—"; }).length, 6);
        }

        // Kante's own font is wider than the one that sizes the heading.
        function test_kanteHeadingsAreWhole() {
            KanteStyle.kind = 1;
            waitForRendering(batteryPage);
            var cut = cutTexts(batteryPage, []);
            KanteStyle.kind = 0;
            compare(cut, []);
        }

        function cutTexts(item, found) {
            if (item.visible && item.truncated === true) { found.push(item.text); }
            for (var i = 0; i < item.children.length; i++) { cutTexts(item.children[i], found); }
            return found;
        }

        function test_seedingFromConfigDoesNotTriggerSave() {
            root.configData = {
                battery: {
                    charge_limit_max_pct: { enabled: true, value: 80 },
                    charge_rate_c: { enabled: true, value: 0.5 },
                    charge_rate_soc_threshold_pct: 60
                }
            };
            compare(root.savedPatches.length, 0);
            verify(batteryPage.configLoaded);
            compare(batteryPage.clValue, 80);
            compare(batteryPage.rateC, 0.5);
            compare(batteryPage.socThresholdPct, 60);
        }

        function test_applyChargeLimit_clampsToValidRange() {
            batteryPage.clEnabled = true;
            batteryPage.clValue = 5; // below the hardware minimum of 25
            batteryPage.applyChargeLimit();
            compare(root.savedPatches[0].battery.charge_limit_max_pct.value, 25);

            root.savedPatches = [];
            batteryPage.clValue = 500;
            batteryPage.applyChargeLimit();
            compare(root.savedPatches[0].battery.charge_limit_max_pct.value, 100);
        }

        function test_applyRateLimit_forcesFullRateWhenDisabled() {
            batteryPage.rateEnabled = false;
            batteryPage.rateC = 0.2; // stale value from before the checkbox was unticked
            batteryPage.applyRateLimit();
            compare(root.savedPatches[0].battery.charge_rate_c.value, 1.0);
            compare(root.savedPatches[0].battery.charge_rate_c.enabled, false);
        }

        function test_applyRateLimit_clampsToValidRange() {
            batteryPage.rateEnabled = true;
            batteryPage.rateC = 0.01; // below the 0.05C minimum
            batteryPage.applyRateLimit();
            compare(root.savedPatches[0].battery.charge_rate_c.value, 0.05);
        }

        function test_chargeLimitSlider_debouncesRapidMovesIntoOneSave() {
            batteryPage.clEnabled = true;
            batteryPage.clValue = 60; batteryPage.scheduleChargeLimitApply();
            batteryPage.clValue = 70; batteryPage.scheduleChargeLimitApply();
            batteryPage.clValue = 90; batteryPage.scheduleChargeLimitApply();

            compare(root.savedPatches.length, 0, "must not save before the debounce window elapses");
            wait(500);
            compare(root.savedPatches.length, 1, "three rapid moves must coalesce into a single save");
            compare(root.savedPatches[0].battery.charge_limit_max_pct.value, 90);
        }

        function test_rateLimitSlider_debouncesRapidMovesIntoOneSave() {
            batteryPage.rateEnabled = true;
            batteryPage.rateC = 0.3; batteryPage.scheduleRateLimitApply();
            batteryPage.rateC = 0.6; batteryPage.scheduleRateLimitApply();

            wait(500);
            compare(root.savedPatches.length, 1);
            compare(root.savedPatches[0].battery.charge_rate_c.value, 0.6);
        }

        function test_socThreshold_canBeCleared() {
            batteryPage.rateEnabled = true;
            batteryPage.socThresholdPct = 50;
            batteryPage.applyRateLimit();
            compare(root.savedPatches[0].battery.charge_rate_soc_threshold_pct, 50);

            batteryPage.socThresholdPct = null;
            batteryPage.applyRateLimit();
            compare(root.savedPatches[1].battery.charge_rate_soc_threshold_pct, null);
        }
    }
}
