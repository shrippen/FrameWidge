.pragma library

// Fan curve presets ({ name, curve, activity_id, power_source }) in the
// service's schema (config.rs).

// Power sources a preset can be tagged with; "" for none.
var SOURCES = ["", "ac", "battery"];

// Curve::default() in service/src/config.rs: what a missing field means. A test
// holds them equal.
var DEFAULTS = {
    sensors: [],
    points: [[40, 0], [60, 40], [75, 80], [85, 100]],
    hysteresis_c: 2,
    rate_limit_pct_per_step: 100,
    poll_ms: 2000
};

// A curve as text that is equal for curves the service runs alike.
function comparable(curve) {
    var given = curve || {};
    var value = function(key) {
        return given[key] === undefined || given[key] === null ? DEFAULTS[key] : given[key];
    };
    var rate = value("rate_limit_pct_per_step");

    // No down rate: the fan slows as it speeds up.
    var down = given.rate_limit_down_pct_per_step || rate;

    return JSON.stringify([value("points"), value("hysteresis_c"), rate, down,
                           value("poll_ms"), value("sensors").slice().sort()]);
}

function sameCurve(a, b) {
    return comparable(a) === comparable(b);
}

function indexOf(presets, name) {
    return presets.findIndex(function(p) { return p.name === name; });
}

// The preset the service runs, -1 for none. Of several with that curve the one
// named `lastName`, else the first.
function running(presets, mode, curve, lastName) {
    if (mode !== "curve") { return -1; }

    var wanted = comparable(curve);
    var matches = function(p) { return comparable(p.curve) === wanted; };
    var last = indexOf(presets, lastName);
    if (last >= 0 && matches(presets[last])) { return last; }
    return presets.findIndex(matches);
}

// The change for SetConfig that loads a preset.
function patch(preset) {
    // null, not left out: the service merges patches, a missing key keeps the old rate.
    var curve = Object.assign({ rate_limit_down_pct_per_step: null }, preset.curve);
    return { fan: { mode: "curve", curve: curve } };
}

function untagged(preset) {
    return Object.assign({}, preset, { power_source: null });
}

// A copy with `preset` added or replacing its namesake. One preset per power
// source: it takes the tag over.
function saved(presets, preset) {
    var updated = presets.map(function(p) {
        var taken = preset.power_source && p.power_source === preset.power_source;
        return taken ? untagged(p) : p;
    });

    var existing = indexOf(updated, preset.name);
    if (existing >= 0) {
        updated[existing] = preset;
    } else {
        updated.push(preset);
    }
    return updated;
}

function without(presets, index) {
    return presets.filter(function(p, i) { return i !== index; });
}

// A deleted preset back at `index`. What came since wins: a namesake keeps it
// out (same array returned), a new owner of its power source keeps the source.
function restored(presets, preset, index) {
    if (indexOf(presets, preset.name) >= 0) { return presets; }

    var taken = presets.some(function(p) { return p.power_source === preset.power_source; });
    var updated = presets.slice();
    updated.splice(index, 0, preset.power_source && taken ? untagged(preset) : preset);
    return updated;
}

// Presets of FrameWidge 1.2 and older (flat curve fields, as JSON) added to the
// service's; a name it already has wins. null: nothing to move.
function migrated(json, servicePresets) {
    var local = [];
    try {
        local = JSON.parse(json || "[]");
    } catch (e) {
        local = [];
    }
    if (!Array.isArray(local) || local.length === 0) { return null; }

    var merged = servicePresets.slice();
    local.forEach(function(p) {
        if (!p.name || indexOf(merged, p.name) >= 0) { return; }

        var curve = {
            points: p.points || [],
            hysteresis_c: p.hysteresis_c !== undefined ? p.hysteresis_c : DEFAULTS.hysteresis_c,
            rate_limit_pct_per_step: Math.max(1, p.rate_limit_pct_per_step || DEFAULTS.rate_limit_pct_per_step),
            poll_ms: p.poll_ms || DEFAULTS.poll_ms,
            sensors: p.sensors || []
        };
        if (p.rate_limit_down_enabled) { curve.rate_limit_down_pct_per_step = p.rate_limit_down_pct_per_step; }
        merged.push({ name: p.name, curve: curve, activity_id: p.activity_id || "", power_source: null });
    });
    return merged;
}
