import QtQuick
import QtTest

import "../../package/contents/ui/js/HeatHint.js" as HeatHint

TestCase {
    name: "HeatHint"

    function test_kind_data() {
        return [
            { tag: "guard on", mode: "manual", duty: 50, guard: true, kind: HeatHint.GUARDING },
            { tag: "guard on, slow", mode: "manual", duty: 5, guard: true, kind: HeatHint.GUARDING },
            { tag: "slow", mode: "manual", duty: 19, guard: false, kind: HeatHint.SLOW },
            { tag: "slow, service before 1.5", mode: "manual", duty: 19, guard: undefined, kind: HeatHint.SLOW_UNGUARDED },
            { tag: "fast enough", mode: "manual", duty: 20, guard: false, kind: HeatHint.NONE },
            { tag: "a curve follows the heat", mode: "curve", duty: 5, guard: false, kind: HeatHint.NONE }
        ];
    }

    function test_kind(row) {
        compare(HeatHint.kind(row.mode, row.duty, { heat_guard: row.guard }), row.kind);
    }

    function test_noReadingYet() {
        compare(HeatHint.kind("manual", 5, null), HeatHint.SLOW_UNGUARDED);
    }
}
