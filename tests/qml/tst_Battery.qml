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

    // 4000 mAh when full, 2000 mAh in it.
    readonly property var half: ({ charging: false, discharging: true, percentage: 50, remaining_capacity_mah: 2000,
                                   last_full_charge_capacity_mah: 4000, present_rate_ma: 1000, charge_limit_max_pct: 80 })

    function minutes(changes) {
        return Battery.minutesLeft(Object.assign({}, half, changes));
    }

    function test_minutesLeft() {
        var charging = { discharging: false, charging: true };
        compare(minutes({}), 120, "until empty");
        compare(minutes(charging), 72, "until the limit of 80 %: 1200 mAh");
        compare(minutes(Object.assign({ charge_limit_max_pct: null }, charging)), 120, "no limit known: until full");
        compare(minutes(Object.assign({ percentage: 80, remaining_capacity_mah: 3200 }, charging)), Battery.UNKNOWN_VALUE, "there already");
    }

    function test_minutesLeft_unknown() {
        compare(minutes({ present_rate_ma: null }), Battery.UNKNOWN_VALUE);
        compare(minutes({ remaining_capacity_mah: null }), Battery.UNKNOWN_VALUE);
        compare(minutes({ present_rate_ma: 10 }), Battery.UNKNOWN_VALUE, "200 h is no forecast");
        compare(minutes({ discharging: false }), Battery.UNKNOWN_VALUE, "nothing flows");
        compare(Battery.minutesLeft(null), Battery.UNKNOWN_VALUE);
    }

    // The load changes all the time; single minutes would only flicker.
    function test_roundMinutes() {
        compare(Battery.roundMinutes(3.4), 3);
        compare(Battery.roundMinutes(0.2), 1);
        compare(Battery.roundMinutes(43), 45);
        compare(Battery.roundMinutes(154), 155);
    }

    // The tray and the tooltip: null is not 0 %.
    function test_soc() {
        compare(Battery.soc({ battery: { percentage: 0 } }), 0);
        compare(Battery.soc({ battery: { percentage: null } }), Battery.UNKNOWN_VALUE);
        compare(Battery.soc(null), Battery.UNKNOWN_VALUE);
    }
}
