import QtQuick
import QtTest

import "../../package/contents/ui/js/Readings.js" as Readings

TestCase {
    name: "Readings"

    function test_fanRpm_data() {
        return [
            { tag: "second fan faster", fans: [{ rpm: 1800 }, { rpm: 3100 }], rpm: 3100 },
            { tag: "first fan faster", fans: [{ rpm: 3100 }, { rpm: 1800 }], rpm: 3100 },
            { tag: "first fan stopped", fans: [{ rpm: 0 }, { rpm: 1800 }], rpm: 1800 },
            { tag: "all stopped", fans: [{ rpm: 0 }, { rpm: 0 }], rpm: 0 },
            { tag: "no fan", fans: [], rpm: -1 }
        ];
    }

    function test_fanRpm(row) {
        compare(Readings.fanRpm({ temps: {}, fans: row.fans }), row.rpm);
    }

    function test_cpuTemp() {
        compare(Readings.cpuTemp({ temps: { "battery": 30, "cpu@4c": 55 } }), 55);
        compare(Readings.cpuTemp({ temps: { "battery": 30 } }), 30, "without an APU sensor the first one");
        compare(Readings.cpuTemp({ temps: {} }), -1);
    }

    function test_beforeTheFirstAnswer() {
        compare(Readings.fanRpm(null), -1);
        compare(Readings.cpuTemp(null), -1);
    }
}
