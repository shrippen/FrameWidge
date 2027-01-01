import QtQuick
import QtTest

import "../../package/contents/ui" as UI

// FanPage.qml reads/writes through an unqualified `root` identifier, which
// QML resolves via the surrounding id scope rather than an import. So the
// fake `root` below just needs `id: root` and the handful of properties/
// functions FanPage actually touches - no real Plasmoid host required.
Item {
    id: root

    property var configData: null
    property var thermalData: null
    property bool serviceOnline: true
    property bool cliPresent: true
    property real cpuTemp: 42
    property int fanRpm: 2000

    property int serviceApi: 3
    property bool expanded: true
    property int loads: 0
    function loadConfig() { loads++; }

    property var savedPatches: []

    // Plasma injects i18n(); real label texts give the layout real widths.
    function i18n(text) {
        for (var i = 1; i < arguments.length; i++) {
            text = text.replace("%" + i, arguments[i]);
        }
        return text;
    }
    function i18nc(context, text) { return i18n.apply(null, Array.prototype.slice.call(arguments, 1)); }
    function saveConfig(patch, callback) {
        savedPatches.push(patch);
        if (callback) callback(true);
    }

    // FanPage reads presets of FrameWidge 1.2 through the unqualified
    // `plasmoid` identifier (a real context property in the actual widget)
    // to move them into the service; mocked the same way `root` is.
    QtObject {
        id: plasmoid
        property QtObject configuration: QtObject {
            property string fanCurvePresetsJson: "[]"
        }
    }

    Component { id: fanPageComponent; UI.FanPage {} }

    TestCase {
        name: "FanPageLogic"
        property var fanPage: null

        // A fresh FanPage per test avoids one test's mutation of shared
        // objects (curvePoints, overrides, ...) leaking into the next.
        function init() {
            root.savedPatches = [];
            root.configData = null;
            root.thermalData = null;
            plasmoid.configuration.fanCurvePresetsJson = "[]";
            fanPage = createTemporaryObject(fanPageComponent, root);
        }

        function test_seedingFromConfigDoesNotTriggerSave() {
            root.configData = {
                fan: { mode: "curve", curve: { points: [[30, 10]], hysteresis_c: 5, rate_limit_pct_per_step: 20, poll_ms: 1000, sensors: ["CPU"] } }
            };
            compare(root.savedPatches.length, 0, "seeding must not itself POST a config patch");
            compare(fanPage.fanMode, "curve");
            compare(fanPage.hysteresisC, 5);
            verify(fanPage.configLoaded);
        }

        // Regression test for the journal-spam loop: seeding assigns a fresh
        // curvePoints array, the CurveEditor's points binding re-emits
        // pointsChanged, and FanPage's handler must not schedule a debounced
        // save for identical content - otherwise saveConfig -> loadConfig ->
        // reseed loops forever at ~1 POST per debounce interval.
        function test_seedingCurvePointsDoesNotScheduleApply() {
            root.configData = {
                fan: { mode: "curve", curve: { points: [[30, 10], [80, 90]], hysteresis_c: 5, rate_limit_pct_per_step: 20, poll_ms: 1000, sensors: [] } }
            };
            wait(600); // outlast the 350 ms apply debounce
            compare(root.savedPatches.length, 0, "reseeding identical state must not schedule a debounced save");
        }

        function test_reseedingOnExternalConfigChangeUpdatesLocalState() {
            root.configData = { fan: { mode: "manual", manual: { duty_pct: 30 } } };
            compare(fanPage.fanMode, "manual");
            compare(fanPage.manualDutyPct, 30);

            // Simulate another tab (or the web UI) changing the mode meanwhile.
            root.configData = { fan: { mode: "disabled" } };
            compare(fanPage.fanMode, "disabled", "page must re-sync to the latest server state");
        }

        // 0 % is a value, not a missing one.
        function test_seed_keepsZeroDuty() {
            root.configData = { fan: { mode: "manual", manual: { duty_pct: 0 } } };
            compare(fanPage.manualDutyPct, 0);
        }

        function test_manualDutySlider_debounceFlushesFinalValue() {
            fanPage.fanMode = "manual";
            root.savedPatches = [];

            fanPage.manualDutyPct = 10; fanPage.scheduleApply();
            fanPage.manualDutyPct = 55; fanPage.scheduleApply();
            fanPage.manualDutyPct = 42; fanPage.scheduleApply();

            compare(root.savedPatches.length, 0, "must not save before the debounce window elapses");
            wait(500);
            compare(root.savedPatches.length, 1, "three rapid moves must coalesce into a single save");
            compare(root.savedPatches[0].fan.manual.duty_pct, 42);
        }

        function test_curveEditorDrag_debouncesIntoOneSave() {
            fanPage.fanMode = "curve";
            root.savedPatches = [];

            fanPage.curvePoints = [[40, 0], [60, 50]]; fanPage.scheduleApply();
            fanPage.curvePoints = [[40, 0], [60, 60]]; fanPage.scheduleApply();
            fanPage.curvePoints = [[40, 0], [60, 70]]; fanPage.scheduleApply();

            wait(500);
            compare(root.savedPatches.length, 1);
            compare(root.savedPatches[0].fan.curve.points, [[40, 0], [60, 70]]);
        }

        function test_buildCurveConfig_includesDownRateWhenEnabled() {
            fanPage.rateLimitDownEnabled = true;
            fanPage.rateLimitDownPctPerStep = 33;
            var cfg = fanPage.buildCurveConfig();
            compare(cfg.rate_limit_down_pct_per_step, 33);
        }

        function test_applyMode_clampsManualDutyToRange() {
            fanPage.fanMode = "manual";
            fanPage.manualDutyPct = 250; // out of range, e.g. from a stale/bad config
            fanPage.applyMode();
            compare(root.savedPatches[0].fan.manual.duty_pct, 100);
        }

        function test_sensorTopology_derivedFromThermalData() {
            root.thermalData = { temps: { CPU: 50, GPU: 40 }, fans: [{ name: "Left" }, { name: "Right" }] };
            compare(fanPage.availableSensors, ["CPU", "GPU"]);
            compare(fanPage.fanCount, 2);
            compare(fanPage.fanNames, ["Left", "Right"]);
        }

        function test_curveLiveMarkers_onePerSelectedSensor() {
            root.thermalData = { temps: { CPU: 55, GPU: 40, SSD: 35 } };
            fanPage.selectedSensors = ["CPU", "GPU"];
            var markers = fanPage.curveLiveMarkers;
            compare(markers.length, 2, "one marker per selected sensor, not collapsed to a single value");
            compare(markers[0].label, "CPU");
            compare(markers[0].temp, 55);
            compare(markers[1].label, "GPU");
            compare(markers[1].temp, 40);
            verify(markers[0].color !== markers[1].color, "different sensors must get different marker colors");
        }

        function test_curveLiveMarkers_fallsBackToGenericCpuWhenNoneSelected() {
            fanPage.selectedSensors = [];
            root.cpuTemp = 47;
            var markers = fanPage.curveLiveMarkers;
            compare(markers.length, 1);
            compare(markers[0].temp, 47);
        }

        // --- Separate down rate ---
        // Patches merge on the service, so switching it off must send null;
        // leaving the key out kept the old rate.
        function test_downRateOff_sendsNull() {
            fanPage.rateLimitDownEnabled = true;
            fanPage.rateLimitDownPctPerStep = 5;
            compare(fanPage.buildCurveConfig().rate_limit_down_pct_per_step, 5);
            fanPage.rateLimitDownEnabled = false;
            var cfg = fanPage.buildCurveConfig();
            verify(cfg.hasOwnProperty("rate_limit_down_pct_per_step"), "the key must be sent to clear it");
            compare(cfg.rate_limit_down_pct_per_step, null);
        }

        function test_seed_nullDownRateIsOff() {
            fanPage.rateLimitDownEnabled = true;
            root.configData = { fan: { mode: "curve", curve: { points: [[40, 0]], hysteresis_c: 2, rate_limit_pct_per_step: 20, poll_ms: 1000, sensors: [], rate_limit_down_pct_per_step: null } } };
            compare(fanPage.rateLimitDownEnabled, false);
        }

        // --- Presets ---
        // The real org.kde.activities model is exercised live (see DESIGN.md
        // for how its id/name/current roles were verified against
        // org.kde.ActivityManager's D-Bus API); these tests drive the pure
        // logic directly via currentActivityId/availableActivities, which
        // FanPage's onCurrentActivityIdChanged handler reacts to the same way
        // regardless of what set them.

        function test_saveCurrentAsPreset_storesActivityMapping() {
            fanPage.curvePoints = [[30, 0], [70, 100]];
            fanPage.saveCurrentAsPreset("Gaming", "activity-123");
            compare(fanPage.presets.length, 1);
            compare(fanPage.presets[0].activity_id, "activity-123");
            compare(fanPage.presets[0].curve.points, [[30, 0], [70, 100]]);
            compare(root.savedPatches[root.savedPatches.length - 1].fan.presets.length, 1, "stored by the service");
        }

        function test_saveCurrentAsPreset_powerSourceMovesFromOtherPreset() {
            fanPage.saveCurrentAsPreset("Quiet", "", "battery");
            fanPage.saveCurrentAsPreset("Silent", "", "battery");
            compare(fanPage.presets[0].power_source, null, "the service allows one preset per power source");
            compare(fanPage.presets[1].power_source, "battery");
        }

        function test_seed_readsPresetsFromServiceConfig() {
            root.configData = { fan: { mode: "curve", presets: [{ name: "Quiet", curve: { points: [[50, 20]] }, activity_id: "", power_source: "ac" }] } };
            compare(fanPage.presets.length, 1);
            fanPage.applyPreset(0);
            compare(fanPage.curvePoints, [[50, 20]]);
        }

        function test_migratesPresetsOfVersion12IntoService() {
            plasmoid.configuration.fanCurvePresetsJson = JSON.stringify([
                { name: "Old", points: [[40, 10]], hysteresis_c: 3, rate_limit_pct_per_step: 10,
                  rate_limit_down_enabled: true, rate_limit_down_pct_per_step: 5, poll_ms: 1000, sensors: ["APU"], activity_id: "a1" }
            ]);
            root.savedPatches = [];
            root.configData = { fan: { mode: "disabled", presets: [] } };

            compare(root.savedPatches.length, 1);
            var moved = root.savedPatches[0].fan.presets[0];
            compare(moved.name, "Old");
            compare(moved.curve.points, [[40, 10]]);
            compare(moved.curve.rate_limit_down_pct_per_step, 5);
            compare(moved.activity_id, "a1");
            compare(plasmoid.configuration.fanCurvePresetsJson, "", "moved once");
        }

        function test_saveCurrentAsPreset_withoutActivityStoresEmptyString() {
            fanPage.saveCurrentAsPreset("Quiet", "");
            compare(fanPage.presets[0].activity_id, "");
        }

        function test_saveCurrentAsPreset_overwritesByName() {
            fanPage.saveCurrentAsPreset("Gaming", "activity-123");
            fanPage.curvePoints = [[50, 50]];
            fanPage.saveCurrentAsPreset("Gaming", "activity-456");
            compare(fanPage.presets.length, 1, "saving under an existing name must replace it, not duplicate it");
            compare(fanPage.presets[0].activity_id, "activity-456");
        }

        function test_applyPreset_forcesCurveMode() {
            fanPage.fanMode = "manual";
            fanPage.saveCurrentAsPreset("Gaming", "");
            fanPage.fanMode = "manual"; // saving doesn't change mode; reset for the actual assertion
            fanPage.applyPreset(0);
            compare(fanPage.fanMode, "curve", "loading a curve preset only means something in curve mode");
        }

        function test_activityChange_autoAppliesMatchingPreset() {
            fanPage.curvePoints = [[20, 0], [80, 100]];
            fanPage.saveCurrentAsPreset("Gaming", "activity-123");
            fanPage.fanMode = "disabled";
            root.savedPatches = [];

            fanPage.currentActivityId = "activity-123";

            compare(fanPage.fanMode, "curve");
            compare(fanPage.curvePoints, [[20, 0], [80, 100]]);
            compare(fanPage.selectedPresetIndex, 0);
        }

        function test_activityChange_ignoresWhenNoPresetMatches() {
            fanPage.saveCurrentAsPreset("Gaming", "activity-123");
            fanPage.fanMode = "disabled";

            fanPage.currentActivityId = "some-other-activity";

            compare(fanPage.fanMode, "disabled", "an unmapped activity must not touch the current fan mode");
        }

        function test_activityNameFor_looksUpAvailableActivities() {
            fanPage.availableActivities = [{ id: "a1", name: "Gaming" }, { id: "a2", name: "Work" }];
            compare(fanPage.activityNameFor("a2"), "Work");
            compare(fanPage.activityNameFor("missing"), "");
        }

        // Collects the visible spin boxes below `item` (duck-typed: SpinBox
        // is the only control with up/down indicators).
        function spinBoxes(item, found) {
            for (var i = 0; i < item.children.length; i++) {
                var c = item.children[i];
                if (!c.visible) {
                    continue;
                }
                if (c.up !== undefined && c.down !== undefined && c.stepSize !== undefined) {
                    found.push(c);
                }
                spinBoxes(c, found);
            }
            return found;
        }

        // The curve settings must fit the 432 px popup: a spin box past the
        // right edge clips its arrows and widens the page (curve editor too).
        function test_curveControls_fitPopupWidth() {
            var popupWidth = 432;
            fanPage.width = popupWidth;
            root.configData = { fan: { mode: "curve", curve: { points: [[40, 0], [85, 100]], hysteresis_c: 2, rate_limit_pct_per_step: 20, poll_ms: 1000, sensors: [] } } };
            waitForRendering(fanPage);

            var boxes = spinBoxes(fanPage, []);
            verify(boxes.length >= 4, "hysteresis, rate, down rate, poll");
            for (var i = 0; i < boxes.length; i++) {
                var right = boxes[i].mapToItem(fanPage, boxes[i].width, 0).x;
                verify(right <= popupWidth, "spin box " + i + " ends at " + right);
            }
        }

        // --- Settings per fan ---

        function twoFans(overrides, mode) {
            root.thermalData = { temps: { CPU: 50 }, fans: [{ name: "Left", rpm: 2100 }, { name: "Right", rpm: 2600 }] };
            root.configData = {
                fan: {
                    mode: mode || "manual", manual: { duty_pct: 40 }, overrides: overrides || [],
                    curve: { points: [[30, 10], [80, 90]], hysteresis_c: 2, rate_limit_pct_per_step: 50, poll_ms: 2000, sensors: [] }
                }
            };
        }

        function lastPatch() { return root.savedPatches[root.savedPatches.length - 1]; }

        function test_tabsOnlyWithSeveralFans() {
            twoFans();
            verify(findChild(fanPage, "fanTab1"));
            compare(findChild(fanPage, "fanTab1").text, "Right");
            root.thermalData = { temps: {}, fans: [{ rpm: 2100 }] };
            verify(!findChild(fanPage, "fanTab1"));
        }

        function test_ownDutyForOneFan() {
            twoFans();
            fanPage.showFan(1);
            verify(!fanPage.editable, "follows all fans");
            compare(fanPage.liveRpm, 2600);

            fanPage.setOwn(true);
            compare(lastPatch().fan.overrides, [{ index: 1, manual: { duty_pct: 40 } }]);
            verify(fanPage.editable);

            fanPage.manualDutyPct = 70;
            fanPage.applyMode();
            compare(lastPatch().fan.overrides, [{ index: 1, manual: { duty_pct: 70 } }]);
            compare(lastPatch().fan.manual, undefined, "the duty of all fans stays");
        }

        function test_followingAllFansAgainClearsTheOverride() {
            twoFans([{ index: 1, manual: { duty_pct: 70 } }]);
            fanPage.showFan(1);
            compare(fanPage.manualDutyPct, 70);
            fanPage.setOwn(false);
            compare(lastPatch().fan.overrides, []);
        }

        function test_ownCurveKeepsTheOwnDuty() {
            twoFans([{ index: 0, manual: { duty_pct: 70 } }], "curve");
            fanPage.showFan(0);
            verify(!fanPage.editable);
            fanPage.setOwn(true);
            var own = lastPatch().fan.overrides[0];
            compare(own.manual.duty_pct, 70);
            compare(own.curve.points, [[30, 10], [80, 90]]);
        }

        function test_waitingChangeIsSavedForItsFan() {
            twoFans([{ index: 1, manual: { duty_pct: 70 } }]);
            fanPage.manualDutyPct = 55;
            fanPage.scheduleApply();
            fanPage.showFan(1);
            compare(lastPatch().fan.manual, { duty_pct: 55 });
            compare(lastPatch().fan.overrides, [{ index: 1, manual: { duty_pct: 70 } }]);
            compare(root.savedPatches.length, 1);
        }

        function test_changingTheModeKeepsAFollowingFan() {
            twoFans();
            fanPage.showFan(1);
            fanPage.fanMode = "curve";
            fanPage.applyMode();
            compare(lastPatch().fan, { mode: "curve" });
        }

        function test_presetIsForAllFans() {
            var own = { points: [[20, 20]], hysteresis_c: 3, rate_limit_pct_per_step: 50, poll_ms: 2000 };
            twoFans([{ index: 1, curve: own }], "curve");
            fanPage.showFan(1);
            fanPage.presets = [{ name: "Quiet", curve: { points: [[50, 30]] } }];
            fanPage.applyPreset(0);
            compare(fanPage.activeFan, -1);
            compare(lastPatch().fan.curve.points, [[50, 30]]);
            compare(lastPatch().fan.overrides[0].curve.points, [[20, 20]]);
        }

        function test_curveEditorShowsTheChosenFanAfterAnEdit() {
            twoFans([{ index: 1, curve: { points: [[20, 20], [70, 70]], hysteresis_c: 2, rate_limit_pct_per_step: 50, poll_ms: 2000 } }], "curve");
            var editor = findChild(fanPage, "curveEditor");
            editor.points = [[30, 11], [80, 90]]; // as the editor does on every edit
            fanPage.showFan(1);
            compare(editor.points, [[20, 20], [70, 70]]);
        }

        function test_presetKeepsAWaitingChangeOfOneFan() {
            var own = { points: [[20, 20]], hysteresis_c: 3, rate_limit_pct_per_step: 50, poll_ms: 2000 };
            twoFans([{ index: 1, curve: own }], "curve");
            fanPage.showFan(1);
            fanPage.presets = [{ name: "Quiet", curve: { points: [[50, 30]] } }];
            fanPage.curvePoints = [[20, 90]];
            fanPage.scheduleApply();
            fanPage.applyPreset(0);
            compare(lastPatch().fan.overrides[0].curve.points, [[20, 90]]);
        }

        function test_pollIntervalIsForAllFans() {
            twoFans([{ index: 1, curve: { points: [[20, 20]], hysteresis_c: 3, rate_limit_pct_per_step: 50, poll_ms: 200 } }], "curve");
            verify(findChild(fanPage, "pollField").visible);
            fanPage.showFan(1);
            verify(!findChild(fanPage, "pollField").visible, "the service steps all fans at one interval");
        }

        // --- Measured speeds ---

        function test_measuredSpeedBesideTheDuty() {
            twoFans();
            var label = findChild(fanPage, "dutyLabel");
            compare(label.text, "40%");
            fanPage.calibration = { fans: [{ index: 0, points: [[0, 0], [100, 5000]] }, { index: 1, points: [[0, 0], [100, 4000]] }] };
            compare(label.text, "40% ≈ 2000 RPM");
            fanPage.showFan(1);
            compare(label.text, "40% ≈ 1600 RPM");
        }

        function test_lowDutyWarns() {
            root.configData = { fan: { mode: "manual", manual: { duty_pct: 19 } } };
            var hint = findChild(fanPage, "heatHint");
            verify(hint && hint.text.indexOf("slow") > 0, "no warning at 19 %");
            compare(hint.text.indexOf("90"), -1, "a service before 1.5 has no guard");
            root.thermalData = { temps: { CPU: 50 }, fans: [{ rpm: 2100 }], heat_guard: false };
            verify(hint.text.indexOf("90") > 0, hint.text);
            fanPage.manualDutyPct = 20;
            compare(hint.text, "");
            fanPage.manualDutyPct = 5;
            fanPage.fanMode = "curve";
            compare(hint.text, "", "a curve follows the temperature");
        }

        function test_heatGuardIsShown() {
            root.configData = { fan: { mode: "manual", manual: { duty_pct: 50 } } };
            var hint = findChild(fanPage, "heatHint");
            verify(hint);
            root.thermalData = { temps: { CPU: 92 }, fans: [{ rpm: 2100 }], heat_guard: true };
            verify(hint.text.indexOf("Too hot") === 0, hint.text);
            root.thermalData = { temps: { CPU: 70 }, fans: [{ rpm: 2100 }], heat_guard: false };
            compare(hint.text, "");
        }

        function test_measuringNeedsTheNewService() {
            twoFans();
            var button = findChild(fanPage, "calibrateButton");
            verify(button.visible);
            root.serviceApi = 2;
            verify(!button.visible);
            root.serviceApi = 3;
        }
    }
}
