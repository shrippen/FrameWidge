import QtQuick
import QtTest

import "../../package/contents/ui" as UI
import "../../package/contents/ui/js/Api.js" as Api
import "../../package/contents/ui/Kante"
import "MockBus.js" as MockBus

// ProfilesPage against the mock backend, with main.qml's settings store.
Item {
    id: root
    width: 460
    height: 700

    property alias configData: serviceConfig.values
    property alias saveError: serviceConfig.saveError
    property var powerData: null

    UI.ServiceConfig { id: serviceConfig }

    function saveConfig(patch, callback) { serviceConfig.save(patch, callback); }

    // As main.qml: report, then read Power() anew.
    function setPowerProfile(name, callback) {
        Api.setPowerProfile(name, function(ok, data, error) {
            serviceConfig.report(ok, error);
            if (ok) loadPower();
            if (callback) callback(ok);
        });
    }

    function loadPower() {
        Api.get("Power", function(ok, data) {
            if (ok && data) root.powerData = data;
        });
    }

    // Plasma injects i18n().
    function i18n(text) {
        for (var i = 1; i < arguments.length; i++) {
            text = text.replace("%" + i, arguments[i]);
        }
        return text;
    }
    function i18nc(context, text, arg) { return text.replace("%1", arg); }

    Component { id: pageComponent; UI.ProfilesPage { width: 440 } }

    TestCase {
        name: "ProfilesPage"
        when: windowShown
        property bool mockRunning: false
        property var page: null

        readonly property var quietCurve: ({ points: [[50, 0], [90, 60]], hysteresis_c: 3,
                                             rate_limit_pct_per_step: 20, poll_ms: 1000, sensors: ["cpu@4c"] })
        readonly property var quiet: ({ name: "Quiet", power_profile: "power-saver",
                                        fan: { mode: "curve", manual: null, curve: quietCurve, overrides: [] },
                                        charge_limit_max_pct: { enabled: true, value: 80 } })
        readonly property var travel: ({ name: "Travel", power_profile: "balanced",
                                         fan: { mode: "disabled", manual: null, curve: null, overrides: [] },
                                         charge_limit_max_pct: null })

        function initTestCase() {
            var answered = false;
            MockBus.call("Requests", function(ok) { mockRunning = ok; answered = true; });
            tryVerify(function() { return answered; }, 3000);
        }

        function init() {
            if (!mockRunning) skip("mock backend not running; run via tests/run_unit_tests.sh");
            var done = false;
            MockBus.call("Reset", function() { done = true; });
            tryVerify(function() { return done; }, 2000);

            KanteStyle.kind = 0;
            root.saveError = "";
            root.powerData = null;
            serviceConfig.values = null;
            serviceConfig.json = "";
            page = createTemporaryObject(pageComponent, root);
        }

        // The service with these profiles, read by the page.
        function load(profiles) {
            var done = false;
            serviceConfig.save({ profiles: profiles }, function() { done = true; });
            root.loadPower();
            tryVerify(function() { return done && root.powerData !== null && root.configData !== null; }, 2000);
            tryCompare(page.profiles, "length", profiles.length, 2000);
            wait(100); // the rows are laid out
        }

        // The members called since Reset().
        function calls() {
            var members = null;
            var done = false;
            MockBus.call("Requests", function(ok, text) {
                members = JSON.parse(text).map(function(r) { return r.member; });
                done = true;
            });
            tryVerify(function() { return done; }, 2000);
            return members;
        }

        function all(name, item, found) {
            item = item || page;
            found = found || [];
            if (item.objectName === name && item.visible) found.push(item);
            for (var i = 0; i < item.children.length; i++) {
                all(name, item.children[i], found);
            }
            return found;
        }

        function test_apply_setsAllThree() {
            load([quiet, travel]);
            compare(page.activeIndex, 1, "Travel is the default state");

            page.apply(quiet);
            verify(page.applying);
            page.apply(travel);
            tryCompare(page, "applying", false, 2000);
            tryVerify(function() { return root.powerData.profile.active === "power-saver"; }, 2000);

            compare(root.configData.fan.mode, "curve", "the second choice was ignored");
            compare(root.configData.fan.curve.points, quietCurve.points);
            compare(root.configData.battery.charge_limit_max_pct, { enabled: true, value: 80 });
            tryCompare(page, "activeIndex", 0, 2000);

            page.apply(travel);
            tryCompare(page, "activeIndex", 1, 2000);
            compare(root.configData.battery.charge_limit_max_pct.enabled, false);
            compare(root.powerData.profile.active, "balanced");
        }

        function test_refusedSave_keepsThePowerProfile() {
            load([quiet]);
            var done = false;
            MockBus.rejectSaves("not authorized", function() { done = true; });
            tryVerify(function() { return done; }, 2000);

            page.apply(quiet);
            tryCompare(page, "applying", false, 2000);
            compare(root.saveError, "not authorized");
            compare(calls().indexOf("SetPowerProfile"), -1);
        }

        function test_clickSpaceAndEnterApply_data() {
            var data = [];
            [0, 1].forEach(function(kind) {
                data.push({ tag: "click " + kind, kind: kind, key: 0 });
                data.push({ tag: "space " + kind, kind: kind, key: Qt.Key_Space });
                data.push({ tag: "return " + kind, kind: kind, key: Qt.Key_Return });
                data.push({ tag: "enter " + kind, kind: kind, key: Qt.Key_Enter });
            });
            return data;
        }

        function test_clickSpaceAndEnterApply(row) {
            KanteStyle.kind = row.kind;
            load([quiet]);
            var item = all("profileRow")[0];
            if (row.key === 0) {
                mouseClick(item);
            } else {
                item.control.forceActiveFocus();
                keyClick(row.key);
            }
            tryCompare(page, "activeIndex", 0, 2000);
            tryVerify(function() { return all("profileRow")[0].title === "Quiet · active"; }, 2000);
        }

        function test_summary() {
            load([quiet, travel]);
            var rows = all("profileRow");
            compare(rows[0].summary, "Custom curve · Power Saver · Limit 80%");
            compare(rows[1].summary, "Auto · Balanced · Limit 100%");

            root.saveConfig({ fan: { presets: [{ name: "Silent", curve: quietCurve }] } });
            tryCompare(all("profileRow")[0], "summary", "Curve “Silent” · Power Saver · Limit 80%", 2000);
        }

        function test_save_takesTheCurrentState() {
            load([]);
            verify(all("profilesHint").length === 1);
            root.saveConfig({ fan: { mode: "manual", manual: { duty_pct: 35 } },
                              battery: { charge_limit_max_pct: { enabled: true, value: 70 } } });
            tryVerify(function() { return root.configData.fan.mode === "manual"; }, 2000);

            page.save("Desk");
            tryVerify(function() { return root.configData.profiles.length === 1; }, 2000);
            var kept = root.configData.profiles[0];
            compare(kept.fan.manual.duty_pct, 35);
            compare(kept.power_profile, "balanced");
            compare(kept.charge_limit_max_pct.value, 70);
            tryCompare(page, "activeIndex", 0, 2000);
        }

        function test_saveDialog_data() {
            return [{ tag: "system", kind: 0 }, { tag: "kante", kind: 1 }];
        }

        function test_saveDialog(row) {
            KanteStyle.kind = row.kind;
            load([quiet]);
            var dialog = findChild(page, "saveProfileDialog");
            var button = findChild(page, "saveProfile");

            mouseClick(button);
            tryCompare(dialog, "opened", true);
            var field = findChild(dialog.contentItem, "profileName");
            var confirm = findChild(dialog.contentItem, "confirmProfile");
            var hint = findChild(dialog.contentItem, "overwriteHint");
            compare(field.text, "", "nothing chosen yet");
            compare(confirm.enabled, false);

            field.text = "  ";
            compare(confirm.enabled, false);
            field.text = "Quiet";
            compare(hint.visible, true);
            field.text = "Desk";
            compare(hint.visible, false);

            wait(100);
            mouseClick(confirm);
            tryCompare(dialog, "visible", false);
            tryVerify(function() { return root.configData.profiles.length === 2; }, 2000);

            mouseClick(button);
            tryCompare(dialog, "opened", true);
            compare(field.text, "Desk", "the last chosen one");
            compare(hint.visible, true);
            dialog.close();
        }

        function test_deleteAndUndo() {
            load([quiet, travel]);
            mouseClick(all("deleteProfile")[0]);
            tryVerify(function() { return root.configData.profiles.length === 1; }, 2000);
            compare(root.configData.fan.mode, "disabled", "deleting applies nothing");
            compare(all("profileRow").length, 1);

            var line = all("profileUndoLine")[0];
            verify(line.mapToItem(page, 0, 0).y < all("profileRow")[0].mapToItem(page, 0, 0).y, "at its old place");

            wait(100); // the rows are laid out
            mouseClick(findChild(line, "undoDelete"));
            tryVerify(function() { return root.configData.profiles.length === 2; }, 2000);
            compare(root.configData.profiles[0].name, "Quiet");
            compare(all("profileUndoLine").length, 0);
        }

        function test_undoEndsAfterAWhile() {
            page.undoMs = 50;
            load([quiet]);
            page.remove(0);
            tryCompare(page, "deleted", null, 1000);
            compare(all("profileUndoLine").length, 0);
        }

        function test_olderService() {
            root.powerData = { battery: {}, profile: { active: "balanced", available: ["balanced"] } };
            serviceConfig.values = { fan: { mode: "disabled" }, battery: {} };
            compare(page.supported, false);
            compare(all("saveProfile").length, 0);
            compare(all("profilesHint")[0].text, "Profiles need the new service.");
        }
    }
}
