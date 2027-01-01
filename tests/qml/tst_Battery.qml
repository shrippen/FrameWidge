import QtQuick
import QtTest

import "../../package/contents/ui/js/Battery.js" as Battery

TestCase {
    name: "Battery"

    readonly property var idle: ({ charging: false, discharging: false, percentage: 80, charge_limit_max_pct: 80 })

    function state(changes) {
        return Battery.state(Object.assign({}, idle, changes));
    }

    function test_state() {
        compare(state({}), Battery.State.LIMIT_REACHED);
        compare(state({ percentage: 50 }), Battery.State.IDLE);
        compare(state({ percentage: 100, charge_limit_max_pct: 100 }), Battery.State.FULL);
        compare(state({ charge_limit_max_pct: null }), Battery.State.IDLE);
        compare(state({ charging: true }), Battery.State.CHARGING);
        compare(state({ discharging: true }), Battery.State.DISCHARGING);
        compare(state({ charging: null, discharging: null }), Battery.State.UNKNOWN);
        compare(Battery.state(null), Battery.State.UNKNOWN);
    }

    function test_watts() {
        compare(Battery.watts({ present_rate_ma: 1000, present_voltage_mv: 15000 }), 15);
        compare(Battery.watts({ present_rate_ma: null, present_voltage_mv: 15000 }), Battery.UNKNOWN_VALUE);
    }

    // The tray and the tooltip: null is not 0 %.
    function test_soc() {
        compare(Battery.soc({ battery: { percentage: 0 } }), 0);
        compare(Battery.soc({ battery: { percentage: null } }), Battery.UNKNOWN_VALUE);
        compare(Battery.soc(null), Battery.UNKNOWN_VALUE);
    }
}
