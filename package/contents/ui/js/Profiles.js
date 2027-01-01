.pragma library
.import "Presets.js" as Presets
.import "PerFan.js" as PerFan

// Profiles ({ name, fan: { mode, manual, curve, overrides }, power_profile,
// charge_limit_max_pct }) in the service's schema (config.rs). The service only
// keeps them; the widget applies them.

// The charge limit of a setting that is off.
var NO_LIMIT_PCT = 100;

function limitOf(setting) {
    return setting && setting.enabled ? setting.value : NO_LIMIT_PCT;
}

// The current state under `name`. config: Config(); power: the active power
// profile, null without the daemon.
function snapshot(name, config, power) {
    var fan = config.fan;
    return {
        name: name,
        fan: { mode: fan.mode, manual: fan.manual, curve: fan.curve, overrides: fan.overrides || [] },
        power_profile: power || null,
        charge_limit_max_pct: config.battery.charge_limit_max_pct || null
    };
}

// The change for SetConfig that applies a profile. The service merges patches:
// a key left out keeps its old value.
function patch(profile) {
    var wanted = profile.fan;
    var fan = { mode: wanted.mode, overrides: wanted.overrides || [] };
    if (wanted.manual) { fan.manual = wanted.manual; }
    if (wanted.curve) { fan.curve = Presets.patch(wanted).fan.curve; }

    var limit = profile.charge_limit_max_pct || { enabled: false, value: NO_LIMIT_PCT };
    return { fan: fan, battery: { charge_limit_max_pct: limit } };
}

// The power profile to switch to, "" for none. power: Power().profile or null.
function powerTarget(profile, power) {
    var name = profile.power_profile;
    if (!name || !power || power.available.indexOf(name) < 0) { return ""; }
    return power.active === name ? "" : name;
}

// The own settings that count in `mode`, comparable; in Auto none do.
function ownSettings(overrides, mode) {
    var key = PerFan.keyOf(mode);
    if (key === "") { return ""; }

    var own = (overrides || []).filter(function(o) { return o[key]; });
    own.sort(function(a, b) { return a.index - b.index; });
    return JSON.stringify(own.map(function(o) {
        return [o.index, key === "manual" ? o.manual.duty_pct : Presets.comparable(o.curve)];
    }));
}

// Whether the fans run as the profile says. A duty or curve it lacks is not
// applied, so any matches.
function sameFans(wanted, fan) {
    if (wanted.mode !== fan.mode) { return false; }
    if (wanted.mode === "manual" && wanted.manual && (!fan.manual || wanted.manual.duty_pct !== fan.manual.duty_pct)) {
        return false;
    }
    if (wanted.mode === "curve" && wanted.curve && !Presets.sameCurve(wanted.curve, fan.curve)) {
        return false;
    }
    return ownSettings(wanted.overrides, wanted.mode) === ownSettings(fan.overrides, fan.mode);
}

// config: Config(); power: the active power profile or null.
function matches(profile, config, power) {
    if (!sameFans(profile.fan, config.fan)) { return false; }
    if (profile.power_profile && profile.power_profile !== power) { return false; }
    return limitOf(profile.charge_limit_max_pct) === limitOf(config.battery.charge_limit_max_pct);
}

// The profile in effect, -1 for none. Of several the one named `lastName`, else
// the first.
function active(profiles, config, power, lastName) {
    if (!profiles || !config) { return -1; }

    var last = Presets.indexOf(profiles, lastName);
    if (last >= 0 && matches(profiles[last], config, power)) { return last; }
    return profiles.findIndex(function(p) { return matches(p, config, power); });
}

// A copy with `profile` added or replacing its namesake.
function saved(profiles, profile) {
    return Presets.saved(profiles, profile);
}

function without(profiles, index) {
    return Presets.without(profiles, index);
}

// A deleted profile back at `index`; the same array if its name is taken again.
function restored(profiles, profile, index) {
    return Presets.restored(profiles, profile, index);
}

// The lines of the list: { profile, index }, and where one was deleted
// { profile: null, index: -1 } for the undo. deleted: { profile, index } or null.
function rows(profiles, deleted) {
    var list = (profiles || []).map(function(profile, index) {
        return { profile: profile, index: index };
    });
    if (deleted && Presets.indexOf(profiles || [], deleted.profile.name) < 0) {
        list.splice(deleted.index, 0, { profile: null, index: -1 });
    }
    return list;
}

// The fans of a profile: { kind: "auto" | "manual" | "preset" | "curve" |
// "custom", duty | name }. presets: fan.presets, to name the curve.
function fanPart(fan, presets) {
    if (fan.mode === "disabled") { return { kind: "auto" }; }
    if (fan.mode === "manual") { return { kind: "manual", duty: fan.manual ? fan.manual.duty_pct : null }; }
    if (!fan.curve) { return { kind: "curve" }; }

    var index = Presets.running(presets || [], fan.mode, fan.curve, "");
    return index >= 0 ? { kind: "preset", name: presets[index].name } : { kind: "custom" };
}

// What a profile sets, in the order shown: the fans, { kind: "power", name },
// { kind: "limit", pct }.
function summary(profile, presets) {
    var parts = [fanPart(profile.fan, presets)];
    if (profile.power_profile) { parts.push({ kind: "power", name: profile.power_profile }); }
    parts.push({ kind: "limit", pct: limitOf(profile.charge_limit_max_pct) });
    return parts;
}
