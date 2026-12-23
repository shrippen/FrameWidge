.pragma library

// When to warn about a temperature that stays too high.

// A new warning only after it was this much cooler: at the limit itself the
// reading goes back and forth.
var REARM_C = 5;

// Readings further apart than this do not add up to one stretch: the laptop
// slept, the service was away or the clock was changed. Above the slowest poll
// interval of the settings (30 s).
var MAX_GAP_MS = 45000;

function start() {
    return { sinceMs: 0, lastMs: 0, warned: false };
}

// One reading. limit: { c, seconds }. Returns { state, warn }: the state for
// the next reading, and whether to warn now (once per stretch).
function step(state, temp, nowMs, limit) {
    var gap = nowMs - state.lastMs;
    var joined = state.lastMs > 0 && gap >= 0 && gap <= MAX_GAP_MS;
    var next = { sinceMs: joined ? state.sinceMs : 0, lastMs: nowMs, warned: state.warned };

    if (temp <= limit.c) {
        next.sinceMs = 0;
        if (temp <= limit.c - REARM_C) next.warned = false;
        return { state: next, warn: false };
    }

    if (next.sinceMs === 0) next.sinceMs = nowMs;
    var warn = !next.warned && nowMs - next.sinceMs >= limit.seconds * 1000;
    if (warn) next.warned = true;
    return { state: next, warn: warn };
}
