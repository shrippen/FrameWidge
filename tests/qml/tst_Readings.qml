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

    // Names in framework_tool's EXAMPLES.md and Framework's EC sources (hx20, hx30).
    function test_cpuTemp_data() {
        return [
            { tag: "AMD", temps: { "cpu@4c": 55, "cpu_f75303@4d": 48, "local_f75303@4d": 40 }, cpu: 55 },
            { tag: "Intel Core Ultra", temps: { "battery_temp@b": 32, "cpu_f75303@4d": 41, "local_f75397@4c": 40, "peci-temp": 42 }, cpu: 42 },
            { tag: "Intel 11th to 13th Gen", temps: { "Battery": 32, "PECI": 71, "cpu_f75303@4d": 60 }, cpu: 71 },
            { tag: "PECI off", temps: { "Battery": 32, "cpu_f75303@4d": 60 }, cpu: 60 },
            { tag: "unknown names: the hottest", temps: { "a": 30, "b": 64, "c": 40 }, cpu: 64 },
            { tag: "none", temps: {}, cpu: -1 }
        ];
    }

    function test_cpuTemp(row) {
        compare(Readings.cpuTemp({ temps: row.temps }), row.cpu);
    }

    function test_beforeTheFirstAnswer() {
        compare(Readings.fanRpm(null), -1);
        compare(Readings.cpuTemp(null), -1);
    }

    // The sensors a curve runs on, as service/src/sensors.rs (hottest) picks them.
    function test_curveSensors() {
        var temps = { "cpu@4c": 55, ssd: 61, "local_f75303@4d": 40 };
        compare(Readings.curveSensors(temps, ["cpu@4c", "ssd"]), ["cpu@4c", "ssd"]);
        compare(Readings.curveSensors(temps, ["CPU@4C", "gone"]), ["cpu@4c"]);
        compare(Readings.curveSensors(temps, []), ["ssd"]);
        compare(Readings.curveSensors(temps, ["gone"]), ["ssd"]);
        compare(Readings.curveSensors({}, []), []);
    }
}
