.pragma library

// Single numbers for the panel, the tooltip and the popup's header out of a
// Thermal() reply. -1: not known.

var UNKNOWN = -1;

// The APU under the service's name for it (service/src/sensors.rs).
var APU = "cpu@4c";

function cpuTemp(thermal) {
    var temps = thermal && thermal.temps ? thermal.temps : {};
    if (temps[APU] !== undefined) return temps[APU];

    var names = Object.keys(temps);
    return names.length > 0 ? temps[names[0]] : UNKNOWN;
}

// With several fans (Framework 16, Desktop) the fastest: the one that is heard. 0 is a
// reading (standing still), not a missing one.
function fanRpm(thermal) {
    var fans = thermal && thermal.fans ? thermal.fans : [];
    return fans.reduce(function(max, fan) { return Math.max(max, fan.rpm); }, UNKNOWN);
}
