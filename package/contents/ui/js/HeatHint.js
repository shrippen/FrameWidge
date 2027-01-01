.pragma library

// What the Fan page says about heat under a manual duty.

var NONE = "none";
// The service gave the fans to the laptop (heat.rs).
var GUARDING = "guarding";
// Little air; the service steps in when it gets hot.
var SLOW = "slow";
// The same with a service before 1.5, which does not.
var SLOW_UNGUARDED = "slow-unguarded";

var LOW_DUTY_PCT = 20;

// thermal: a Thermal() reply, null before the first one.
function kind(mode, dutyPct, thermal) {
    if (mode !== "manual") { return NONE; }

    var guard = thermal ? thermal.heat_guard : undefined;
    if (guard) { return GUARDING; }
    if (dutyPct >= LOW_DUTY_PCT) { return NONE; }
    return guard === undefined ? SLOW_UNGUARDED : SLOW;
}
