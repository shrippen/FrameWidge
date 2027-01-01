import QtQuick
import QtTest

import "../../package/contents/ui" as UI

Item {
    id: root

    property var powerData: null

    function i18n(text) { return text; }

    property var chosen: []
    property var pendingCallback: null
    function setPowerProfile(name, callback) {
        chosen.push(name);
        pendingCallback = callback;
    }

    Component { id: pickerComponent; UI.PowerProfilePicker {} }

    TestCase {
        name: "PowerProfilePickerLogic"
        property var picker: null

        function init() {
            root.chosen = [];
            root.pendingCallback = null;
            root.powerData = null;
            picker = createTemporaryObject(pickerComponent, root);
        }

        function power(active) {
            return {
                battery: { ac_present: true },
                profile: { active: active, available: ["power-saver", "balanced", "performance"] }
            };
        }

        function test_notLoadedUntilPowerData() {
            verify(!picker.loaded);
            root.powerData = power("balanced");
            verify(picker.loaded);
            compare(picker.activeProfile, "balanced");
        }

        function test_choose_callsServiceOnceAndShowsChoiceAtOnce() {
            root.powerData = power("balanced");
            picker.choose("performance");
            compare(root.chosen, ["performance"]);
            compare(picker.activeProfile, "performance");

            // The service answered; the next poll brings the new state.
            root.pendingCallback(true);
            root.powerData = power("performance");
            compare(picker.activeProfile, "performance");
        }

        function test_choose_activeProfileDoesNothing() {
            root.powerData = power("balanced");
            picker.choose("balanced");
            compare(root.chosen.length, 0);
        }

        function test_failedChoiceFallsBackToReportedProfile() {
            root.powerData = power("balanced");
            picker.choose("power-saver");
            root.pendingCallback(false);
            compare(picker.activeProfile, "balanced");
        }

        function test_profileLabel_knownAndUnknownNames() {
            compare(picker.profileLabel("power-saver"), "Power Saver");
            compare(picker.profileLabel("custom"), "custom");
        }

        function test_withoutProfileDaemon() {
            root.powerData = { battery: { ac_present: false }, profile: null };
            verify(picker.loaded);
            compare(picker.activeProfile, "");
        }
    }
}
