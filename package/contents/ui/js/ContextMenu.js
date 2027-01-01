.pragma library
.import "Presets.js" as Presets

// What the right-click menu offers and the tooltip says about the fans.

var FULL_PCT = 100;
var MODES = ["disabled", "manual", "curve"]; // as in the service's fan.mode

// config: Config(), battery: Power().battery; null before the first answer.
// Returns [{ kind, ... }]:
//
//   mode        name (one of MODES), duty, checked
//   preset      name, index, checked
//   fullCharge  running, enabled
//   separator
function entries(config, battery) {
    if (!config || !config.fan) { return []; }

    var fan = config.fan;
    var presets = fan.presets || [];
    var separator = { kind: "separator" };
    var list = MODES.map(function(mode) {
        return { kind: "mode", name: mode, duty: dutyOf(fan), checked: fan.mode === mode };
    });
    list.push(separator);

    if (presets.length > 0) {
        var running = Presets.running(presets, fan.mode, fan.curve, "");
        presets.forEach(function(p, i) {
            list.push({ kind: "preset", name: p.name, index: i, checked: i === running });
        });
        list.push(separator);
    }

    var charge = fullCharge(config.battery, battery);
    if (charge) { list.push(charge, separator); }
    return list;
}

function dutyOf(fan) {
    return fan.manual ? fan.manual.duty_pct : 0;
}

// null: nothing to lift (no limit below 100 %), or a service before 1.5.
function fullCharge(settings, battery) {
    var limit = settings ? settings.charge_limit_max_pct : null;
    if (!limit || !limit.enabled || !(limit.value < FULL_PCT)) { return null; }
    if (!battery || battery.full_charge === undefined) { return null; }

    var running = !!battery.full_charge;
    var canStart = !!battery.ac_present && !(battery.percentage >= FULL_PCT);
    return { kind: "fullCharge", running: running, enabled: running || canStart };
}

// For the tooltip; "" before the first answer. i18n: the caller's.
function modeText(config, i18n) {
    if (!config || !config.fan) { return ""; }

    var fan = config.fan;
    if (fan.mode === "disabled") { return i18n("Fan mode: Auto"); }
    if (fan.mode === "manual") { return i18n("Fan mode: Manual (%1%)", dutyOf(fan)); }

    var presets = fan.presets || [];
    var running = Presets.running(presets, fan.mode, fan.curve, "");
    return running >= 0 ? i18n("Fan mode: Curve (%1)", presets[running].name) : i18n("Fan mode: Curve");
}
