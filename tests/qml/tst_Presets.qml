import QtQuick
import QtTest

import "../../package/contents/ui/js/Presets.js" as Presets

TestCase {
    name: "Presets"

    readonly property var full: ({ points: [[40, 0], [80, 90]], hysteresis_c: 2, rate_limit_pct_per_step: 100,
                                   rate_limit_down_pct_per_step: null, poll_ms: 2000, sensors: ["a", "b"] })

    function curve(changes) { return Object.assign({}, full, changes); }

    // tests/fixtures/default_config.json is held equal to Config::default().
    function test_defaultsAreTheServices() {
        var request = new XMLHttpRequest();
        request.open("GET", Qt.resolvedUrl("../fixtures/default_config.json"), false);
        request.send();
        var service = JSON.parse(request.responseText).fan.curve;
        for (var key in Presets.DEFAULTS) {
            compare(Presets.DEFAULTS[key], service[key], key);
        }
    }

    function test_sameCurve_data() {
        var short_ = { points: [[40, 0], [80, 90]], sensors: ["b", "a"] };
        return [
            { tag: "missing fields are defaults", a: full, b: short_, same: true },
            { tag: "null is missing", a: full, b: curve({ hysteresis_c: null, poll_ms: null }), same: true },
            { tag: "down rate as up rate", a: full, b: curve({ rate_limit_down_pct_per_step: 100 }), same: true },
            { tag: "own down rate", a: full, b: curve({ rate_limit_down_pct_per_step: 5 }), same: false },
            { tag: "zero hysteresis", a: full, b: curve({ hysteresis_c: 0 }), same: false },
            { tag: "point moved", a: full, b: curve({ points: [[40, 0], [80, 91]] }), same: false },
            { tag: "other sensors", a: full, b: curve({ sensors: ["a"] }), same: false },
            { tag: "rate", a: full, b: curve({ rate_limit_pct_per_step: 20 }), same: false },
            { tag: "poll", a: full, b: curve({ poll_ms: 500 }), same: false }
        ];
    }

    function test_sameCurve(row) {
        compare(Presets.sameCurve(row.a, row.b), row.same);
    }

    function test_running() {
        var presets = [{ name: "A", curve: full }, { name: "B", curve: curve({ poll_ms: 500 }) }, { name: "C", curve: full }];
        compare(Presets.running(presets, "curve", full, ""), 0);
        compare(Presets.running(presets, "curve", full, "C"), 2, "the last chosen of equals");
        compare(Presets.running(presets, "curve", full, "B"), 0, "the chosen one no longer runs");
        compare(Presets.running(presets, "manual", full, "A"), -1);
        compare(Presets.running(presets, "curve", curve({ poll_ms: 700 }), "A"), -1);
    }

    function test_restored() {
        var gone = { name: "A", curve: full, activity_id: "x", power_source: "ac" };
        var other = { name: "B", curve: full, power_source: null };
        compare(Presets.restored([other], gone, 0), [gone, other]);
        compare(Presets.restored([], gone, 3), [gone]);

        var namesake = [{ name: "A", curve: full }];
        verify(Presets.restored(namesake, gone, 0) === namesake);

        var owner = { name: "B", curve: full, power_source: "ac" };
        var back = Presets.restored([owner], gone, 1);
        compare(back[1].power_source, null);
        compare(back[1].activity_id, "x");
        compare(gone.power_source, "ac", "a copy is changed");
    }

    function test_migrated() {
        compare(Presets.migrated("[]", []), null);
        compare(Presets.migrated("not json", []), null);
        compare(Presets.migrated("", []), null);

        var taken = { name: "Kept", curve: full };
        var moved = Presets.migrated(JSON.stringify([{ name: "Kept" }, { name: "Old", points: [[40, 10]] }, { points: [] }]), [taken]);
        compare(moved.length, 2);
        compare(moved[0], taken);
        compare(moved[1].curve, { points: [[40, 10]], hysteresis_c: 2, rate_limit_pct_per_step: 100, poll_ms: 2000, sensors: [] });
    }
}
