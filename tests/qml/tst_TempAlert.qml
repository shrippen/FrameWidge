import QtQuick
import QtTest

import "../../package/contents/ui/js/TempAlert.js" as TempAlert

TestCase {
    name: "TempAlert"

    readonly property var limit: ({ c: 90, seconds: 60 })
    readonly property int stepMs: 10000

    // Feeds one reading every 10 s; returns the seconds at which it warned.
    function warnings(temps) {
        var state = TempAlert.start();
        var warned = [];
        for (var i = 0; i < temps.length; i++) {
            var result = TempAlert.step(state, temps[i], 1000 + i * stepMs, limit);
            state = result.state;
            if (result.warn) warned.push(i * stepMs / 1000);
        }
        return warned;
    }

    function stretch(temp, count) { return Array(count).fill(temp); }

    function test_warnsOnceAfterTheTime() {
        compare(warnings(stretch(95, 20)), [60]);
    }

    function test_atTheLimit_isNotAbove() {
        compare(warnings(stretch(90, 20)), []);
    }

    function test_shortPeak_doesNotWarn() {
        compare(warnings(stretch(95, 6).concat([80], stretch(95, 6))), []);
    }

    function test_warnsAgainOnlyAfterCoolingDown() {
        compare(warnings(stretch(95, 8).concat([88], stretch(95, 8))), [60], "2° below the limit is not cooled down");
        compare(warnings(stretch(95, 8).concat([85], stretch(95, 8))), [60, 150]);
    }

    // The slowest poll the settings allow, each a little late.
    function test_slowestPoll_stillWarns() {
        var state = TempAlert.start();
        var warned = false;
        for (var i = 0; i < 5; i++) {
            var result = TempAlert.step(state, 95, 1000 + i * 30100, limit);
            state = result.state;
            warned = warned || result.warn;
        }
        compare(warned, true);
    }

    function test_sleep_startsAnew_data() {
        return [
            { tag: "slept an hour", jumpMs: 3600000 },
            { tag: "clock set back", jumpMs: -3600000 }
        ];
    }

    function test_sleep_startsAnew(row) {
        var start = 1000000000;
        var state = TempAlert.step(TempAlert.start(), 95, start, limit).state;
        var after = TempAlert.step(state, 95, start + row.jumpMs, limit);
        compare(after.warn, false);
        compare(TempAlert.step(after.state, 95, start + row.jumpMs + stepMs, limit).warn, false);
    }
}
