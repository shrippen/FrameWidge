import QtQuick
import QtTest

import "../../package/contents/ui/js/SensorSeries.js" as SensorSeries

TestCase {
    name: "SensorSeries"

    function test_align_sharesOneTimeline() {
        var series = { CPU: [[1000, 40], [2000, 50], [3000, 60]], GPU: [[2000, 30], [3000, 35]] };
        var out = SensorSeries.align(series, ["CPU", "GPU"]);
        compare(out.times, [1000, 2000, 3000]);
        compare(out.values[0], [40, 50, 60]);
        // GPU starts late: its first value fills the gap.
        compare(out.values[1], [30, 30, 35]);
    }

    function test_align_keepsLastValueOverAGap() {
        var series = { CPU: [[1000, 40], [2000, 50], [3000, 60]], GPU: [[1000, 30], [3000, 35]] };
        compare(SensorSeries.align(series, ["CPU", "GPU"]).values[1], [30, 30, 35]);
    }

    function test_align_keepsSensorOrderForMissingData() {
        var series = { GPU: [[1000, 30]] };
        var out = SensorSeries.align(series, ["CPU", "GPU"]);
        compare(out.values[0], []);
        compare(out.values[1], [30]);
    }

    function test_align_runsOverAGivenTimeline() {
        // The fan failed to read at first: its line must not stretch over the whole axis.
        var out = SensorSeries.align({ "0": [[3000, 2100]] }, ["0"], [1000, 2000, 3000]);
        compare(out.times, [1000, 2000, 3000]);
        compare(out.values[0].length, 3);
    }

    function test_align_emptyHistory() {
        var out = SensorSeries.align({}, ["CPU"]);
        compare(out.times, []);
        compare(out.values, [[]]);
    }

    function test_scale_startsAtATenAndSpansTwenties() {
        var s = SensorSeries.scale([[41, 57], [33]]);
        compare(s.min, 30);
        compare(s.max, 70);
    }

    function test_scale_flatDataStillHasARange() {
        var s = SensorSeries.scale([[50, 50]]);
        compare(s.min, 50);
        compare(s.max, 70);
    }

    function test_scale_withoutDataUsesFullRange() {
        var s = SensorSeries.scale([[]]);
        compare(s.min, 0);
        compare(s.max, 100);
    }

    readonly property var samples: [
        { ts_ms: 1000, temps: ({ CPU: 40, GPU: 30 }), rpms: [2000, 1800] },
        { ts_ms: 3000, temps: ({ CPU: 55 }), rpms: [2400, 1900] },
        { ts_ms: 5000, temps: ({ CPU: 50, GPU: 35 }) }
    ]

    function echo(text, arg) { return text.replace("%1", arg); }

    function test_tempSeries_leavesOutHiddenSensors() {
        var out = SensorSeries.tempSeries(samples, ["CPU"]);
        compare(Object.keys(out), ["GPU"]);
        compare(out.GPU, [[1000, 30], [5000, 35]]);
    }

    function test_rpmSeries_oneLinePerFan() {
        var out = SensorSeries.rpmSeries(samples);
        compare(Object.keys(out), ["0", "1"]);
        compare(out["0"], [[1000, 2000], [3000, 2400]]);
    }

    function test_rpmSeries_withoutReadingsIsEmpty() {
        compare(Object.keys(SensorSeries.rpmSeries([{ ts_ms: 1, temps: ({}), rpms: [] }])), []);
    }

    function test_rpmTop_isAWholeThousand() {
        compare(SensorSeries.rpmTop({ "0": [[1, 3100]] }), 4000);
        compare(SensorSeries.rpmTop({ "0": [[1, 0]] }), 1000);
    }

    function test_ticks_fitTheData() {
        var t = SensorSeries.ticks({ CPU: [[1, 41], [2, 57]] });
        compare(t.step, 5);
        compare(t.min, 35);
        compare(t.max, 65);
        compare(SensorSeries.ticks({}).max, 100);
    }

    function test_nearest_byTime() {
        compare(SensorSeries.nearest([[1000, 1], [2000, 2]], 1600), [2000, 2]);
    }

    function test_stats_overTheSamples() {
        compare(SensorSeries.stats(samples, "CPU"), { min: 40, max: 55, last: 50 });
        compare(SensorSeries.stats(samples, "SSD"), null);
    }

    function test_timeSpan_isTheWindowOnceCovered() {
        var out = SensorSeries.timeSpan(samples, 60000);
        compare(out.ms, 4000, "not covered: the oldest sample");
        compare(SensorSeries.timeSpan(samples, 5000).ms, 5000, "one gap short counts as covered");
        compare(SensorSeries.timeSpan(samples.slice(0, 1), 5000), null);
    }

    function test_agoText_data() {
        return [
            { tag: "now", ms: 0, text: "now" }, { tag: "seconds", ms: 40000, text: "−40 s" },
            { tag: "minutes", ms: 300000, text: "−5 min" }, { tag: "half", ms: 150000, text: "−2:30 min" },
            { tag: "one and five", ms: 65000, text: "−1:05 min" }
        ];
    }

    function test_agoText(row) {
        compare(SensorSeries.agoText(row.ms, echo), row.text);
    }
}
