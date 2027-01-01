.pragma library

// Single numbers for the panel, the tooltip and the popup's header out of a
// Thermal() reply. -1: not known.

var UNKNOWN = -1;

// The CPU's own sensor by the EC's names, best first: AMD, Intel (two names),
// then the board sensor next to the CPU.
var CPU_SENSORS = ["cpu@4c", "peci-temp", "PECI", "cpu_f75303@4d"];

// Without a known name the hottest sensor: the first one may be the battery.
function cpuTemp(thermal) {
    var temps = thermal && thermal.temps ? thermal.temps : {};
    for (var i = 0; i < CPU_SENSORS.length; i++) {
        if (temps[CPU_SENSORS[i]] !== undefined) return temps[CPU_SENSORS[i]];
    }
    return Object.keys(temps).reduce(function(max, name) { return Math.max(max, temps[name]); }, UNKNOWN);
}

// The sensors a fan curve runs on, as the service picks them (sensors.rs,
// hottest): the chosen ones with a reading, else the hottest of all.
// e.g. ({cpu: 55, ssd: 61}, ["gone"]) -> ["ssd"]
function curveSensors(temps, chosen) {
    var names = Object.keys(temps);
    var wanted = chosen.map(function(name) { return name.toLowerCase(); });
    var picked = names.filter(function(name) { return wanted.indexOf(name.toLowerCase()) >= 0; });
    if (picked.length > 0 || names.length === 0) return picked;

    return [names.reduce(function(hot, name) { return temps[name] > temps[hot] ? name : hot; })];
}

// With several fans (Framework 16, Desktop) the fastest: the one that is heard. 0 is a
// reading (standing still), not a missing one.
function fanRpm(thermal) {
    var fans = thermal && thermal.fans ? thermal.fans : [];
    return fans.reduce(function(max, fan) { return Math.max(max, fan.rpm); }, UNKNOWN);
}
