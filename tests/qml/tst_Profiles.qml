import QtQuick
import QtTest

import "../../package/contents/ui/js/Profiles.js" as Profiles

TestCase {
    name: "Profiles"

    readonly property var curve: ({ points: [[40, 0], [80, 90]], hysteresis_c: 2, rate_limit_pct_per_step: 100,
                                    poll_ms: 2000, sensors: ["a"] })
    readonly property var limit80: ({ enabled: true, value: 80 })

    function config(fan, limit) {
        return {
            fan: Object.assign({ mode: "curve", manual: { duty_pct: 40 }, curve: curve, overrides: [] }, fan),
            battery: { charge_limit_max_pct: limit === undefined ? limit80 : limit }
        };
    }

    function profile(name, fan, power, limit) {
        return Profiles.snapshot(name, config(fan, limit), power === undefined ? "balanced" : power);
    }

    function test_snapshot() {
        var state = config({ mode: "manual", presets: [{ name: "x" }], calibration: {} });
        compare(Profiles.snapshot("A", state, "performance"), {
            name: "A",
            fan: { mode: "manual", manual: { duty_pct: 40 }, curve: curve, overrides: [] },
            power_profile: "performance",
            charge_limit_max_pct: limit80
        });

        var bare = Profiles.snapshot("B", config({}, null), null);
        compare(bare.power_profile, null, "no daemon");
        compare(bare.charge_limit_max_pct, null);
    }

    // The service merges patches: what is left out keeps its old value.
    function test_patch() {
        var patch = Profiles.patch(profile("A"));
        compare(patch.fan.mode, "curve");
        compare(patch.fan.curve.rate_limit_down_pct_per_step, null);
        compare(patch.fan.curve.points, curve.points);
        compare(patch.fan.overrides, []);
        compare(patch.battery.charge_limit_max_pct, limit80);

        var empty = Profiles.patch({ name: "B", fan: { mode: "disabled", manual: null, curve: null }, charge_limit_max_pct: null });
        compare(Object.keys(empty.fan).sort(), ["mode", "overrides"]);
        compare(empty.battery.charge_limit_max_pct, { enabled: false, value: 100 });
    }

    function test_powerTarget() {
        var power = { active: "balanced", available: ["balanced", "performance"] };
        compare(Profiles.powerTarget(profile("A", {}, "performance"), power), "performance");
        compare(Profiles.powerTarget(profile("A", {}, "balanced"), power), "", "already active");
        compare(Profiles.powerTarget(profile("A", {}, "power-saver"), power), "", "not available");
        compare(Profiles.powerTarget(profile("A", {}, null), power), "");
        compare(Profiles.powerTarget(profile("A", {}, "performance"), null), "", "no daemon");
    }

    function test_matches_data() {
        var duty = function(index, pct) { return { index: index, manual: { duty_pct: pct }, curve: null }; };
        var own = function(index, points) { return { index: index, curve: { points: points }, manual: null }; };
        return [
            { tag: "as saved", saved: {}, now: {}, same: true },
            { tag: "other mode", saved: {}, now: { mode: "disabled" }, same: false },
            { tag: "curve moved", saved: {}, now: { curve: { points: [[40, 10]] } }, same: false },
            { tag: "duty in curve mode", saved: {}, now: { manual: { duty_pct: 90 } }, same: true },
            { tag: "duty in manual mode", saved: { mode: "manual" }, now: { mode: "manual", manual: { duty_pct: 90 } }, same: false },
            { tag: "curve in manual mode", saved: { mode: "manual" }, now: { mode: "manual", curve: { points: [] } }, same: true },
            { tag: "own curve added", saved: {}, now: { overrides: [own(1, [[40, 10]])] }, same: false },
            { tag: "own curves in any order", saved: { overrides: [own(0, [[40, 1]]), own(1, [[40, 2]])] },
              now: { overrides: [own(1, [[40, 2]]), own(0, [[40, 1]])] }, same: true },
            { tag: "own duty counts not in curve mode", saved: {}, now: { overrides: [duty(0, 70)] }, same: true },
            { tag: "own duty", saved: { mode: "manual", overrides: [duty(0, 70)] },
              now: { mode: "manual", overrides: [duty(0, 60)] }, same: false },
            { tag: "overrides in Auto", saved: { mode: "disabled" }, now: { mode: "disabled", overrides: [duty(0, 70)] }, same: true }
        ];
    }

    function test_matches(row) {
        compare(Profiles.matches(profile("A", row.saved), config(row.now), "balanced"), row.same);
    }

    function test_matchesPowerAndLimit() {
        verify(!Profiles.matches(profile("A"), config(), "performance"));
        verify(!Profiles.matches(profile("A"), config(), null));
        verify(Profiles.matches(profile("A", {}, null), config(), "performance"), "a profile without one");

        var off = { enabled: false, value: 80 };
        verify(!Profiles.matches(profile("A"), config({}, off), "balanced"));
        verify(Profiles.matches(profile("A", {}, "balanced", null), config({}, off), "balanced"), "off is 100 %");
        verify(Profiles.matches(profile("A", {}, "balanced", null), config({}, { enabled: true, value: 100 }), "balanced"));
    }

    function test_active() {
        var profiles = [profile("A"), profile("B", { mode: "disabled" }), profile("C")];
        compare(Profiles.active(profiles, config(), "balanced", ""), 0);
        compare(Profiles.active(profiles, config(), "balanced", "C"), 2, "the last chosen of equals");
        compare(Profiles.active(profiles, config(), "balanced", "B"), 0, "the chosen one no longer runs");
        compare(Profiles.active(profiles, config(), "performance", "A"), -1);
        compare(Profiles.active(undefined, config(), "balanced", ""), -1);
        compare(Profiles.active(profiles, null, null, ""), -1);
    }

    function test_saveDeleteRestore() {
        var a = profile("A"), b = profile("B"), newA = profile("A", { mode: "disabled" });
        compare(Profiles.saved([a, b], newA), [newA, b]);
        compare(Profiles.saved([b], a), [b, a]);
        compare(Profiles.without([a, b], 0), [b]);
        compare(Profiles.restored([b], a, 0), [a, b]);

        var namesake = [newA];
        verify(Profiles.restored(namesake, a, 0) === namesake);
    }

    function test_rows() {
        var a = profile("A"), b = profile("B");
        compare(Profiles.rows(undefined, null), []);
        compare(Profiles.rows([b], { profile: a, index: 0 }), [{ profile: null, index: -1 }, { profile: b, index: 0 }]);
        compare(Profiles.rows([a], { profile: b, index: 1 }).length, 2);
        compare(Profiles.rows([a], { profile: a, index: 0 }).length, 1, "the name is back");
    }

    function test_summary() {
        var presets = [{ name: "Quiet", curve: curve }];
        compare(Profiles.summary(profile("A"), presets),
                [{ kind: "preset", name: "Quiet" }, { kind: "power", name: "balanced" }, { kind: "limit", pct: 80 }]);
        compare(Profiles.summary(profile("A", {}, null, null), []), [{ kind: "custom" }, { kind: "limit", pct: 100 }]);
        compare(Profiles.summary(profile("A", { mode: "disabled" }), presets)[0], { kind: "auto" });
        compare(Profiles.summary(profile("A", { mode: "manual" }), presets)[0], { kind: "manual", duty: 40 });
        compare(Profiles.fanPart({ mode: "curve", curve: null }, presets), { kind: "curve" });
    }
}
