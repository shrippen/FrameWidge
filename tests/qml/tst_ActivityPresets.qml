import QtQuick
import QtTest

import "../../package/contents/ui" as UI

// A change of the Plasma activity loads its fan curve preset, with no page
// open. `activities` stands in for Plasma's ActivityModel.
Item {
    id: root

    function i18n(text) { return text; }

    readonly property var config: ({ fan: { mode: "disabled", presets: [
        { name: "Quiet", curve: { points: [[50, 20]] }, activity_id: "home" },
        { name: "Loud", curve: { points: [[40, 60]], rate_limit_down_pct_per_step: 5 }, activity_id: "work" }
    ] } })

    Component {
        id: presetsComponent
        UI.ActivityPresets { activityModel: ListModel {} }
    }

    TestCase {
        name: "ActivityPresets"

        property var switcher: null
        property var switches: []

        function init() {
            switches = [];
            switcher = createTemporaryObject(presetsComponent, root);
            switcher.switched.connect(function(index, patch) { switches.push({ index: index, patch: patch }); });
            switcher.activityModel.append({ id: "home", name: "Home", current: false });
            switcher.activityModel.append({ id: "work", name: "Work", current: false });
        }

        function activate(id) {
            for (var i = 0; i < switcher.activityModel.count; i++) {
                switcher.activityModel.setProperty(i, "current", switcher.activityModel.get(i).id === id);
            }
        }

        function test_listsTheActivities() {
            compare(switcher.activities, [{ id: "home", name: "Home" }, { id: "work", name: "Work" }]);
        }

        // Login, restart of Plasma: the settings made by hand stay.
        function test_firstActivity_doesNotSwitch() {
            activate("work");
            switcher.config = root.config;
            compare(switcher.currentActivityId, "work");
            compare(switches.length, 0);
        }

        function test_change_loadsThePresetOfTheActivity() {
            switcher.config = root.config;
            activate("home");
            activate("work");
            compare(switches.length, 1);
            compare(switches[0].index, 1);
            compare(switches[0].patch, { fan: { mode: "curve", curve: { points: [[40, 60]], rate_limit_down_pct_per_step: 5 } } });
        }

        // The service merges patches: a preset without a down rate must clear it.
        function test_presetWithoutDownRate_clearsIt() {
            switcher.config = root.config;
            activate("work");
            activate("home");
            compare(switches[0].patch.fan.curve.rate_limit_down_pct_per_step, null);
        }

        function test_changeBeforeTheSettings_isCaughtUp() {
            activate("home");
            activate("work");
            compare(switches.length, 0);
            switcher.config = root.config;
            compare(switches.length, 1);
            compare(switches[0].index, 1);
        }

        // Later settings do not load the preset again over a change by hand.
        function test_newSettings_doNotSwitchAgain() {
            switcher.config = root.config;
            activate("home");
            activate("work");
            switcher.config = JSON.parse(JSON.stringify(root.config));
            compare(switches.length, 1);
        }

        function test_activityWithoutPreset_keepsTheSettings() {
            switcher.config = root.config;
            activate("home");
            switcher.activityModel.append({ id: "other", name: "Other", current: false });
            activate("other");
            compare(switches.length, 0);
        }
    }
}
