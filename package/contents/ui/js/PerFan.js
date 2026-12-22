.pragma library

// Settings and measured speeds per fan, in the service's schema (config.rs).

// Stands for "all fans" where a fan's index is asked for.
var ALL = -1;

// The own settings of a fan ({ index, manual, curve }), {} without any.
function own(overrides, fan) {
    return overrides.find(function(o) { return o.index === fan; }) || {};
}

// The key of an own setting that a fan mode uses; "" for Auto.
function keyOf(mode) {
    return mode === "manual" || mode === "curve" ? mode : "";
}

// A copy with `key` ("manual" or "curve") of one fan set; null removes it, and
// the entry with its last setting.
function withOwn(overrides, fan, key, value) {
    var entry = Object.assign({ index: fan }, own(overrides, fan));
    delete entry[key];
    if (value !== null) entry[key] = value;

    var updated = overrides.filter(function(o) { return o.index !== fan; });
    if (entry.manual || entry.curve) updated.push(entry);
    return updated.sort(function(a, b) { return a.index - b.index; });
}

// Measured speed at a duty, between two points linear; -1 if not measured.
// For all fans the fastest one's, as everywhere else in the widget.
function rpmAt(calibration, fan, duty) {
    if (!calibration) return -1;

    // Up to 1.4 only the first fan was kept.
    var fans = calibration.fans || [{ index: 0, points: calibration.points || [] }];
    return fans.reduce(function(max, f) {
        if (fan !== ALL && f.index !== fan) return max;
        return Math.max(max, between(f.points, duty));
    }, -1);
}

function between(points, duty) {
    for (var i = 1; i < points.length; i++) {
        var from = points[i - 1], to = points[i];
        if (duty < from[0] || duty > to[0] || to[0] === from[0]) continue;
        return Math.round(from[1] + (to[1] - from[1]) * (duty - from[0]) / (to[0] - from[0]));
    }
    return -1;
}
