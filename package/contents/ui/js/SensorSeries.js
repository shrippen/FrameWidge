.pragma library

// Shapes the Sensors tab history: lines per sensor and fan, their scales, the
// time axis and what the list below shows.

// series: { name: [[ts_ms, temp], ...] }, names: the sensor list in its fixed
// order. Returns { values: [[temp, ...] per name], times: [ts_ms, ...] }.
// Every line runs over the same timeline; a sensor without a sample at a
// timestamp keeps its last value (its first one before it starts). A sensor
// without any data (e.g. deselected) gets an empty list, so it draws nothing
// but the other lines keep their colors.
// timeline: all timestamps, if the lines may not cover them (optional).
function align(series, names, timeline) {
    var times = timeline && timeline.length > 0 ? timeline : timesOf(series, names);

    var values = [];
    for (var i = 0; i < names.length; i++) {
        var data = series[names[i]] || [];
        if (data.length === 0) { values.push([]); continue; }

        var byTime = {};
        for (var d = 0; d < data.length; d++) byTime[data[d][0]] = data[d][1];

        var line = [];
        var last = data[0][1];
        for (var t = 0; t < times.length; t++) {
            if (byTime[times[t]] !== undefined) last = byTime[times[t]];
            line.push(last);
        }
        values.push(line);
    }
    return { values: values, times: times };
}

// Every timestamp of the lines once, rising.
function timesOf(series, names) {
    var seen = {};
    var times = [];
    for (var n = 0; n < names.length; n++) {
        var pts = series[names[n]] || [];
        for (var p = 0; p < pts.length; p++) {
            if (seen[pts[p][0]]) {
                continue;
            }
            seen[pts[p][0]] = true;
            times.push(pts[p][0]);
        }
    }
    return times.sort(function(a, b) { return a - b; });
}

// Scale of the temperature axis: starts at a whole ten and spans a multiple
// of 20, so the quarter grid lines land on multiples of 5. Returns { min, max }.
function scale(values) {
    var lo = Infinity, hi = -Infinity;
    for (var i = 0; i < values.length; i++) {
        for (var k = 0; k < values[i].length; k++) {
            lo = Math.min(lo, values[i][k]);
            hi = Math.max(hi, values[i][k]);
        }
    }
    if (lo === Infinity) return { min: 0, max: 100 };

    var min = Math.floor(lo / 10) * 10;
    var span = Math.max(20, Math.ceil((hi - min) / 20) * 20);
    return { min: min, max: min + span };
}

// One line per sensor not in `hidden`: { name: [[ts_ms, temp], ...] }.
function tempSeries(samples, hidden) {
    var out = {};
    for (var i = 0; i < samples.length; i++) {
        var temps = samples[i].temps || {};
        for (var name in temps) {
            if (hidden.indexOf(name) >= 0) {
                continue;
            }
            if (!out[name]) {
                out[name] = [];
            }
            out[name].push([samples[i].ts_ms, temps[name]]);
        }
    }
    return out;
}

// One line per fan from the samples' `rpms`, keyed "0", "1", ...
function rpmSeries(samples) {
    var out = {};
    for (var i = 0; i < samples.length; i++) {
        var rpms = samples[i].rpms || [];
        for (var fan = 0; fan < rpms.length; fan++) {
            if (typeof rpms[fan] !== "number") {
                continue;
            }
            if (!out[fan]) {
                out[fan] = [];
            }
            out[fan].push([samples[i].ts_ms, rpms[fan]]);
        }
    }
    return out;
}

// Top of the speed axis: the next whole thousand, so its quarters are round.
var RPM_STEP = 1000;

function rpmTop(series) {
    var hi = 0;
    for (var name in series) {
        for (var i = 0; i < series[name].length; i++) {
            hi = Math.max(hi, series[name][i][1]);
        }
    }
    return Math.max(1, Math.ceil(hi / RPM_STEP)) * RPM_STEP;
}

// Rounds a raw gridline step to 1, 2, 5 or 10 times a power of ten.
function niceStep(raw) {
    if (raw <= 0) {
        return 1;
    }
    var magnitude = Math.pow(10, Math.floor(Math.log(raw) / Math.LN10));
    var residual = raw / magnitude;
    var nice = residual < 1.5 ? 1 : residual < 3 ? 2 : residual < 7 ? 5 : 10;
    return nice * magnitude;
}

// Temperature axis of the System style: fitted to the data with a step of
// headroom, not 0-100. Returns { min, max, step }.
function ticks(series) {
    var lo = Infinity, hi = -Infinity;
    for (var name in series) {
        for (var i = 0; i < series[name].length; i++) {
            lo = Math.min(lo, series[name][i][1]);
            hi = Math.max(hi, series[name][i][1]);
        }
    }
    if (lo === Infinity) {
        return { min: 0, max: 100, step: 20 };
    }

    var step = niceStep(Math.max(1, (hi - lo) / 4));
    return {
        min: Math.floor(lo / step) * step - step,
        max: Math.ceil(hi / step) * step + step,
        step: step
    };
}

// The point of a line closest to time `t`; the line is not empty.
function nearest(points, t) {
    var best = points[0];
    for (var i = 1; i < points.length; i++) {
        if (Math.abs(points[i][0] - t) < Math.abs(best[0] - t)) {
            best = points[i];
        }
    }
    return best;
}

// { min, max, last } of a sensor over the samples, null without a reading.
function stats(samples, name) {
    var out = null;
    for (var i = 0; i < samples.length; i++) {
        var value = (samples[i].temps || {})[name];
        if (typeof value !== "number") {
            continue;
        }
        if (!out) {
            out = { min: value, max: value, last: value };
            continue;
        }
        out.min = Math.min(out.min, value);
        out.max = Math.max(out.max, value);
        out.last = value;
    }
    return out;
}

// What the time axis spans: { from, to, ms } of the drawn samples, null with
// fewer than two. `ms` is the window once the history covers it (up to one and
// a half sample gaps short), else the age of the oldest sample.
function timeSpan(samples, windowMs) {
    if (samples.length < 2) {
        return null;
    }
    var from = samples[0].ts_ms;
    var to = samples[samples.length - 1].ts_ms;
    var gap = samples[1].ts_ms - from;
    var covered = to - from + gap * 1.5 >= windowMs;
    return { from: from, to: to, ms: covered ? windowMs : to - from };
}

// Caption `ms` before now: "−5 min", "−2:30 min", "−40 s", "now".
function agoText(ms, i18n) {
    var seconds = Math.round(ms / 1000);
    if (seconds <= 0) {
        return i18n("now");
    }
    if (seconds < 60) {
        return i18n("−%1 s", seconds);
    }
    var rest = seconds % 60;
    var minutes = (seconds - rest) / 60;
    if (rest === 0) {
        return i18n("−%1 min", minutes);
    }
    return i18n("−%1 min", minutes + ":" + (rest < 10 ? "0" : "") + rest);
}
