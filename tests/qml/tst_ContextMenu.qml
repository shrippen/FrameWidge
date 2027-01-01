import QtQuick
import QtTest

import "../../package/contents/ui" as UI
import "../../package/contents/ui/js/ContextMenu.js" as ContextMenu

// The right-click menu of the widget.
Item {
    id: root

    function i18n(text) {
        for (var i = 1; i < arguments.length; i++) {
            text = text.replace("%" + i, arguments[i]);
        }
        return text;
    }

    readonly property var quiet: ({ points: [[50, 20]], sensors: [] })
    readonly property var loud: ({ points: [[40, 60]], sensors: [] })

    function config(mode, curve) {
        return {
            fan: { mode: mode, manual: { duty_pct: 35 }, curve: curve || quiet, presets: [
                { name: "Quiet", curve: quiet }, { name: "Loud", curve: loud }] },
            battery: { charge_limit_max_pct: { enabled: true, value: 80 } }
        };
    }

    readonly property var plugged: ({ ac_present: true, percentage: 60, full_charge: false })

    Component { id: menuComponent; UI.ContextMenu {} }
    SignalSpy { id: saveSpy; signalName: "saveRequested" }
    SignalSpy { id: chargeSpy; signalName: "fullChargeRequested" }
    SignalSpy { id: actionsSpy; signalName: "actionsChanged" }

    TestCase {
        name: "ContextMenu"

        function entry(list, kind, name) {
            return list.find(function(e) { return e.kind === kind && (name === undefined || e.name === name); });
        }

        function test_entries_markWhatRuns() {
            var list = ContextMenu.entries(config("curve", loud), plugged);
            verify(entry(list, "mode", "curve").checked);
            verify(!entry(list, "mode", "disabled").checked);
            verify(entry(list, "preset", "Loud").checked);
            verify(!entry(list, "preset", "Quiet").checked);

            list = ContextMenu.entries(config("manual"), plugged);
            verify(entry(list, "mode", "manual").checked);
            compare(entry(list, "mode", "manual").duty, 35);
            verify(!entry(list, "preset", "Quiet").checked, "no preset runs in manual mode");
        }

        function test_entries_withoutAnswerAreEmpty() {
            compare(ContextMenu.entries(null, plugged), []);
        }

        function test_entries_fullCharge_data() {
            return [
                { tag: "on AC", battery: plugged, limit: true, there: true, enabled: true },
                { tag: "on battery", battery: { ac_present: false, percentage: 60, full_charge: false }, limit: true, there: true, enabled: false },
                { tag: "full", battery: { ac_present: true, percentage: 100, full_charge: false }, limit: true, there: true, enabled: false },
                { tag: "running, unplugged", battery: { ac_present: false, percentage: 60, full_charge: true }, limit: true, there: true, enabled: true },
                { tag: "no limit", battery: plugged, limit: false, there: false },
                { tag: "old service", battery: { ac_present: true, percentage: 60 }, limit: true, there: false },
                { tag: "no reading", battery: null, limit: true, there: false }
            ];
        }

        function test_entries_fullCharge(row) {
            var values = config("curve");
            values.battery.charge_limit_max_pct.enabled = row.limit;
            var found = entry(ContextMenu.entries(values, row.battery), "fullCharge");
            compare(!!found, row.there);
            if (row.there) { compare(found.enabled, row.enabled); }
        }

        function menu(values, battery) {
            var made = createTemporaryObject(menuComponent, root, { config: values, battery: battery });
            saveSpy.target = made;
            chargeSpy.target = made;
            actionsSpy.target = made;
            saveSpy.clear();
            chargeSpy.clear();
            actionsSpy.clear();
            return made;
        }

        function action(made, text) {
            var found = made.actions.find(function(a) { return a.text === text; });
            verify(found, text + " not among " + made.actions.map(function(a) { return a.text; }));
            return found;
        }

        function test_actions_inTheirOrder() {
            var texts = menu(config("curve"), plugged).actions.map(function(a) { return a.isSeparator ? "-" : a.text; });
            compare(texts, ["Fan: Auto", "Fan: Manual (35%)", "Fan: Curve", "-", "Preset “Quiet”", "Preset “Loud”", "-", "Charge full once", "-"]);
        }

        function test_modeAction_savesTheModeAlone() {
            var auto = action(menu(config("curve"), plugged), "Fan: Auto");
            auto.trigger();
            compare(saveSpy.count, 1);
            compare(saveSpy.signalArguments[0][0], { fan: { mode: "disabled" } });
            verify(!auto.checked, "the mark waits for the service");
        }

        function test_presetAction_loadsItsCurve() {
            action(menu(config("manual"), plugged), "Preset “Loud”").trigger();
            var patch = saveSpy.signalArguments[0][0];
            compare(patch.fan.mode, "curve");
            compare(patch.fan.curve.points, [[40, 60]]);
            compare(patch.fan.curve.rate_limit_down_pct_per_step, null);
        }

        function test_fullChargeAction_startsAndStops() {
            action(menu(config("curve"), plugged), "Charge full once").trigger();
            compare(chargeSpy.signalArguments[0][0], true);
            action(menu(config("curve"), { ac_present: true, percentage: 60, full_charge: true }), "Cancel full charge").trigger();
            compare(chargeSpy.signalArguments[0][0], false);
        }

        // An open menu must not be rebuilt with every poll.
        function test_sameState_keepsTheActions() {
            var made = menu(config("curve"), plugged);
            made.battery = { ac_present: true, percentage: 61, full_charge: false };
            made.config = config("curve");
            compare(actionsSpy.count, 0);
        }

        // Opening the menu asks for the state; the answer comes while it is open.
        function test_newState_changesTheActionsInPlace() {
            var made = menu(config("curve"), plugged);
            var curve = action(made, "Fan: Curve");
            var charge = action(made, "Charge full once");
            action(made, "Fan: Manual (35%)").trigger(); // a click must not freeze the mark

            made.config = config("manual");
            made.battery = { ac_present: false, percentage: 60, full_charge: false };
            compare(actionsSpy.count, 0, "the same entries");
            verify(!curve.checked);
            verify(action(made, "Fan: Manual (35%)").checked);
            verify(!charge.enabled);

            var fewer = config("manual");
            fewer.fan.presets.pop();
            made.config = fewer;
            compare(actionsSpy.count, 1, "a preset less");
        }

        function test_modeText() {
            var tr = root.i18n;
            compare(ContextMenu.modeText(config("disabled"), tr), "Fan mode: Auto");
            compare(ContextMenu.modeText(config("manual"), tr), "Fan mode: Manual (35%)");
            compare(ContextMenu.modeText(config("curve"), tr), "Fan mode: Curve (Quiet)");
            compare(ContextMenu.modeText(config("curve", { points: [[1, 1]] }), tr), "Fan mode: Curve");
            compare(ContextMenu.modeText(null, tr), "");
        }
    }
}
