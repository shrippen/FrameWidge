.pragma library

// Pure color-selection logic, decoupled from Kirigami.Theme/plasmoid so it
// can be unit tested with plain values instead of a live Plasma host.

// QML's color property doesn't accept CSS hsl() strings (only #hex, named
// colors, and Qt.hsla()), and Canvas expects a plain string too - so this
// converts HSL to a #rrggbb string itself rather than depending on either.
function hslToHex(hue, saturationPct, lightnessPct) {
    var s = saturationPct / 100, l = lightnessPct / 100;
    var c = (1 - Math.abs(2 * l - 1)) * s;
    var x = c * (1 - Math.abs((hue / 60) % 2 - 1));
    var m = l - c / 2;
    var r = 0, g = 0, b = 0;
    if (hue < 60) { r = c; g = x; b = 0; }
    else if (hue < 120) { r = x; g = c; b = 0; }
    else if (hue < 180) { r = 0; g = c; b = x; }
    else if (hue < 240) { r = 0; g = x; b = c; }
    else if (hue < 300) { r = x; g = 0; b = c; }
    else { r = c; g = 0; b = x; }

    function toHex(v) {
        var hex = Math.round((v + m) * 255).toString(16);
        return hex.length === 1 ? "0" + hex : hex;
    }
    return "#" + toHex(r) + toHex(g) + toHex(b);
}

// bg: the theme's background color.
function isDark(bg) {
    return 0.299 * bg.r + 0.587 * bg.g + 0.114 * bg.b < 0.5;
}

// Color of a sensor on every page, by its place in the sensor list `names`:
// neighbours are far apart in hue (golden angle), and dark themes get
// lighter lines. kanteColor: KanteStyle.dataColor in the Kante styles, else null.
var FIRST_HUE = 210;
var GOLDEN_ANGLE = 137.5;

function sensorColor(name, names, dark, kanteColor) {
    var i = names.indexOf(name);
    if (kanteColor) return kanteColor(i);
    return hslToHex((FIRST_HUE + i * GOLDEN_ANGLE) % 360, 65, dark ? 68 : 40);
}

// Color of a fan's speed line: as sensorColor, but starting at green, apart
// from the first sensors.
var FIRST_FAN_HUE = 125;

function fanColor(index, dark, kanteColor) {
    if (kanteColor) {
        return kanteColor(index);
    }
    return hslToHex((FIRST_FAN_HUE + index * GOLDEN_ANGLE) % 360, 45, dark ? 62 : 36);
}

// --- Configurable value bands: tray text, and for temperatures the dots too ---
//
// Each display mode (temp/rpm/soc) maps to an ordered list of bands
// [{ upTo: <number|null>, color: <token|#rrggbb> }, ...]. A band matches when
// value <= upTo; the last band is always open-ended (upTo: null) so every
// value above the last threshold still gets a color.
//
// Band colors are either theme tokens ("positive"/"neutral"/"negative"/
// "text"/"disabled"), resolved against the colors map the caller passes in so
// the defaults automatically follow the active Plasma/Breeze color scheme, or
// literal "#rrggbb" strings for custom colors picked in the KCM color dialog.

function defaultOverlayBands() {
    return {
        temp: [
            { upTo: 60, color: "positive" },
            { upTo: 80, color: "neutral" },
            { upTo: null, color: "negative" }
        ],
        rpm: [
            { upTo: 2500, color: "positive" },
            { upTo: 4000, color: "neutral" },
            { upTo: null, color: "negative" }
        ],
        // SoC is inverted: low charge is bad, high charge is good.
        soc: [
            { upTo: 20, color: "negative" },
            { upTo: 50, color: "neutral" },
            { upTo: null, color: "positive" }
        ]
    };
}

var overlayBandModes = ["temp", "rpm", "soc"];
var bandColorTokens = ["positive", "neutral", "negative", "text", "disabled"];

function isValidBand(band) {
    if (!band || typeof band !== "object") return false;
    if (band.upTo !== null && typeof band.upTo !== "number") return false;
    if (typeof band.color !== "string") return false;
    if (bandColorTokens.indexOf(band.color) !== -1) return true;
    return /^#[0-9a-fA-F]{6}$/.test(band.color);
}

// Parses the kcfg JSON string into a { temp, rpm, soc } band map, falling
// back to the defaults per mode whenever the stored value is missing or
// invalid - the tray must never end up colorless because of a hand-edited
// config file.
function parseOverlayBands(json) {
    var defaults = defaultOverlayBands();
    var parsed;
    try {
        parsed = JSON.parse(json);
    } catch (e) {
        return defaults;
    }
    if (!parsed || typeof parsed !== "object") return defaults;

    var result = {};
    for (var i = 0; i < overlayBandModes.length; i++) {
        var mode = overlayBandModes[i];
        var bands = parsed[mode];
        if (!Array.isArray(bands)) { result[mode] = defaults[mode]; continue; }

        var cleaned = [];
        // Interior bands (all but the last) must have a real threshold; a
        // null there would swallow every higher band, so it gets dropped.
        for (var j = 0; j < bands.length - 1; j++) {
            if (!isValidBand(bands[j])) continue;
            if (bands[j].upTo !== null) cleaned.push({ upTo: bands[j].upTo, color: bands[j].color });
        }
        // The last band always becomes the open-ended catch-all.
        var last = bands[bands.length - 1];
        if (isValidBand(last)) cleaned.push({ upTo: null, color: last.color });

        result[mode] = cleaned.length > 0 ? cleaned : defaults[mode];
    }
    return result;
}

// The theme colors behind the band tokens. theme: Kirigami.Theme.
function themeColors(theme) {
    return {
        disabled: theme.disabledTextColor,
        negative: theme.negativeTextColor,
        neutral: theme.neutralTextColor,
        positive: theme.positiveTextColor,
        text: theme.textColor
    };
}

function resolveBandColor(color, colors) {
    if (colors[color] !== undefined) return colors[color]; // theme token
    return color; // literal #rrggbb
}

// colors: { disabled, negative, neutral, positive, text }
function gradeBandColor(serviceOnline, value, bands, colors) {
    if (!serviceOnline) return colors.disabled;
    if (value === undefined || value === null || isNaN(value) || value < 0) return colors.text;
    for (var i = 0; i < bands.length; i++) {
        if (bands[i].upTo === null || value <= bands[i].upTo) {
            return resolveBandColor(bands[i].color, colors);
        }
    }
    return colors.text; // unreachable for normalized bands, defensive
}

// Color of a temperature by the user's bands, for every place that shows it.
function tempColor(serviceOnline, temp, bandsJson, colors) {
    return gradeBandColor(serviceOnline, temp, parseOverlayBands(bandsJson).temp, colors);
}

// --- Adapter for KanteBandEditor ---
//
// The config keeps thresholds ("up to N", the last band open-ended);
// KanteBandEditor edits lower bounds ("from N, until the next row").
//
//   config  [ {upTo: 60, positive}, {upTo: 80, neutral}, {upTo: null, negative} ]
//   Kante   [ {value: 0, green},    {value: 60, orange},  {value: 80, red} ]
//
// The first row always starts at `min`; its value is not editable in effect.

function toKanteBands(bands, min, colors) {
    var out = [];
    for (var i = 0; i < bands.length; i++) {
        out.push({
            value: i === 0 ? min : bands[i - 1].upTo,
            color: resolveBandColor(bands[i].color, colors)
        });
    }
    return out;
}

function colorToHex(c) {
    if (typeof c === "string") return c.toLowerCase();
    function h(v) {
        var s = Math.round(v * 255).toString(16);
        return s.length === 1 ? "0" + s : s;
    }
    return "#" + h(c.r) + h(c.g) + h(c.b);
}

// A color equal to a theme token's color is stored as the token, so it keeps
// following the color scheme; anything else becomes a fixed #rrggbb.
function bandColorFor(color, colors) {
    for (var i = 0; i < bandColorTokens.length; i++) {
        var token = bandColorTokens[i];
        if (colors[token] !== undefined && Qt.colorEqual(colors[token], color)) return token;
    }
    return colorToHex(color);
}

// Thresholds end up whole numbers, strictly rising, within [min, max]; a row
// that cannot fit any more is dropped.
function fromKanteBands(kanteBands, min, max, colors) {
    var out = [];
    var prev = min - 1;
    for (var i = 0; i < kanteBands.length - 1; i++) {
        var upTo = Math.min(max, Math.max(prev + 1, Math.round(kanteBands[i + 1].value)));
        if (upTo <= prev) continue;
        out.push({ upTo: upTo, color: bandColorFor(kanteBands[i].color, colors) });
        prev = upTo;
    }
    if (kanteBands.length > 0) {
        out.push({ upTo: null, color: bandColorFor(kanteBands[kanteBands.length - 1].color, colors) });
    }
    return out;
}
