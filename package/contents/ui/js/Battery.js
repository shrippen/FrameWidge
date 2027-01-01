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
