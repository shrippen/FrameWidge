import QtTest

import "../../package/contents/ui/js/PerFan.js" as PerFan

TestCase {
    name: "PerFan"

    readonly property var measured: ({ fans: [{ index: 0, points: [[0, 0], [50, 2000], [100, 5000]] }, { index: 1, points: [[0, 0], [50, 2600], [100, 4000]] }] })

    function test_ownSettings() {
        var one = PerFan.withOwn([], 1, "manual", { duty_pct: 70 });
        compare(one, [{ index: 1, manual: { duty_pct: 70 } }]);
        var both = PerFan.withOwn(one, 0, "manual", { duty_pct: 30 });
        compare(both.map(function(o) { return o.index; }), [0, 1]);
        compare(one.length, 1, "copies");
        compare(PerFan.withOwn(one, 1, "manual", null), []);
        compare(PerFan.own(one, 0), {});
    }

    function test_removingOneSettingKeepsTheOther() {
        var own = [{ index: 1, manual: { duty_pct: 70 }, curve: { points: [] } }];
        compare(PerFan.withOwn(own, 1, "curve", null), [{ index: 1, manual: { duty_pct: 70 } }]);
    }

    function test_rpmAt_data() {
        return [
            { tag: "measured point", fan: 0, duty: 50, rpm: 2000 },
            { tag: "between two", fan: 0, duty: 75, rpm: 3500 },
            { tag: "zero", fan: 0, duty: 0, rpm: 0 },
            { tag: "all: the fastest", fan: PerFan.ALL, duty: 50, rpm: 2600 },
            { tag: "unknown fan", fan: 3, duty: 50, rpm: -1 },
        ];
    }
    function test_rpmAt(data) { compare(PerFan.rpmAt(measured, data.fan, data.duty), data.rpm); }

    function test_rpmAtOlderTables() {
        compare(PerFan.rpmAt(null, 0, 50), -1);
        // framework-control's and 1.4's: only the first fan.
        compare(PerFan.rpmAt({ points: [[0, 0], [100, 4000]] }, 0, 50), 2000);
        compare(PerFan.rpmAt({ points: [[0, 0], [100, 4000]] }, 1, 50), -1);
    }
}
