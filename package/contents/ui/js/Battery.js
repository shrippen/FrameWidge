.pragma library

// What Power().battery says, for the Battery page and the tray. The service
// sends null for what it cannot read.

var UNKNOWN_VALUE = -1;
var FULL_PCT = 100;

var State = { UNKNOWN: 0, CHARGING: 1, DISCHARGING: 2, LIMIT_REACHED: 3, FULL: 4, IDLE: 5 };

function known(value) {
    return value !== undefined && value !== null;
}

// Discharging counts on AC too (a charger too weak for the load).
function state(battery) {
    if (!battery) return State.UNKNOWN;
    if (battery.discharging) return State.DISCHARGING;
    if (battery.charging) return State.CHARGING;
    if (!known(battery.charging) || !known(battery.discharging)) return State.UNKNOWN;

    // Neither: say why.
    var pct = battery.percentage;
    var limit = battery.charge_limit_max_pct;
    if (!known(pct)) return State.IDLE;
    if (pct >= FULL_PCT) return State.FULL;
    return known(limit) && pct >= limit ? State.LIMIT_REACHED : State.IDLE;
}

// Power into or out of the battery, without a sign.
function watts(battery) {
    if (!known(battery.present_rate_ma) || !known(battery.present_voltage_mv)) return UNKNOWN_VALUE;
    return battery.present_rate_ma * battery.present_voltage_mv / 1000000;
}

// State of charge out of a Power() reply.
function soc(power) {
    var battery = power ? power.battery : null;
    return battery && known(battery.percentage) ? battery.percentage : UNKNOWN_VALUE;
}

// The level charging stops at.
function target(battery) {
    return known(battery.charge_limit_max_pct) ? Math.min(FULL_PCT, battery.charge_limit_max_pct) : FULL_PCT;
}

// Longer is no forecast: hardly any current flows.
var MAX_MINUTES = 48 * 60;

// Minutes until empty or, charging, until `target`, at the current of now.
//
//   charging:  |■■■■■□□□|··|  limit 80 %
//               in it  left
function minutesLeft(battery) {
    var flow = state(battery);
    if (flow !== State.CHARGING && flow !== State.DISCHARGING) {
        return UNKNOWN_VALUE;
    }
    if (!battery.present_rate_ma || !known(battery.remaining_capacity_mah)) {
        return UNKNOWN_VALUE;
    }

    var left = battery.remaining_capacity_mah;
    if (flow === State.CHARGING) {
        if (!battery.last_full_charge_capacity_mah) {
            return UNKNOWN_VALUE;
        }
        left = battery.last_full_charge_capacity_mah * target(battery) / 100 - left;
    }
    var minutes = left * 60 / battery.present_rate_ma;
    return minutes > 0 && minutes <= MAX_MINUTES ? minutes : UNKNOWN_VALUE;
}

// From 10 minutes on in steps of 5: the load changes, single minutes would flicker.
function roundMinutes(minutes) {
    return minutes < 10 ? Math.max(1, Math.round(minutes)) : Math.round(minutes / 5) * 5;
}
