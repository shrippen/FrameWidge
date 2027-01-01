import QtQuick
import QtTest

import "../../package/contents/ui/js/SensorNames.js" as SensorNames

TestCase {
    name: "SensorNames"

    function same(text) { return text; }

    function test_labels_namesWhatTheServiceReports_data() {
        return [
            { tag: "cpu@4c", label: "CPU" }, { tag: "APU", label: "CPU" },
            { tag: "PECI", label: "CPU" }, { tag: "peci-temp", label: "CPU" },
            { tag: "local_f75303@4d", label: "Mainboard" }, { tag: "F75303_Local", label: "Mainboard" },
            { tag: "local_f75397@4c", label: "Mainboard" },
            { tag: "cpu_f75303@4d", label: "Near the CPU" }, { tag: "F75303_CPU", label: "Near the CPU" },
            { tag: "ddr_f75303@4d", label: "RAM" }, { tag: "F75303_DDR", label: "RAM" },
            { tag: "Battery", label: "Battery" }, { tag: "gpu@4d", label: "GPU" },
            { tag: "battery_temp@b", label: "battery_temp@b" }, { tag: "toString", label: "toString" }
        ];
    }

    function test_labels_namesWhatTheServiceReports(row) {
        compare(SensorNames.labels([row.tag], same)[row.tag], row.label);
    }

    function test_labels_addTheRawNameToTwins() {
        var out = SensorNames.labels(["cpu@4c", "PECI", "ssd"], same);
        compare(out["cpu@4c"], "CPU (cpu@4c)");
        compare(out["PECI"], "CPU (PECI)");
        compare(out["ssd"], "ssd");
    }

    function test_labels_areTranslated() {
        var out = SensorNames.labels(["cpu_f75303@4d"], function(text) { return "<" + text + ">"; });
        compare(out["cpu_f75303@4d"], "<Near the CPU>");
    }
}
