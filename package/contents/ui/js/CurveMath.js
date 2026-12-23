.pragma library

// Pure coordinate math for the fan curve editor, kept free of any QML
// Item state so it can be unit tested without instantiating a Canvas.

function tempToX(temp, width, padLeft, padRight, tempMin, tempMax) {
    var w = width - padLeft - padRight;
    return padLeft + ((temp - tempMin) / (tempMax - tempMin)) * w;
}

function dutyToY(duty, height, padTop, padBottom, dutyMin, dutyMax) {
    var h = height - padTop - padBottom;
    return padTop + (1 - (duty - dutyMin) / (dutyMax - dutyMin)) * h;
}

function xToTemp(x, width, padLeft, padRight, tempMin, tempMax) {
    var w = width - padLeft - padRight;
    var raw = tempMin + ((x - padLeft) / w) * (tempMax - tempMin);
    return Math.round(Math.max(tempMin, Math.min(tempMax, raw)));
}

function yToDuty(y, height, padTop, padBottom, dutyMin, dutyMax) {
    var h = height - padTop - padBottom;
    var raw = dutyMax - ((y - padTop) / h) * (dutyMax - dutyMin);
    return Math.round(Math.max(dutyMin, Math.min(dutyMax, raw)));
}

// KanteCurveEditor works on [{x, y}] (temperature, duty); the config and the
// backend keep [[temp, duty], ...].
function toKantePoints(points) {
    var out = [];
    for (var i = 0; i < points.length; i++) {
        out.push({ x: points[i][0], y: points[i][1] });
    }
    return out;
}

function fromKantePoints(points) {
    var out = [];
    for (var i = 0; i < points.length; i++) {
        out.push([points[i].x, points[i].y]);
    }
    return out;
}

// The curve as the service runs it: framed by 0 °C -> 0 % and 100 °C -> 100 %.
function framed(points) {
    return [[0, 0]].concat(points, [[100, 100]]);
}

// Duty the service sets at `temp`; the same steps as duty_at in
// service/src/fan.rs. e.g. 87 °C past the last point [75, 80] -> 90 %.
function dutyAt(temp, points) {
    var curve = framed(points);
    for (var i = 1; i < curve.length; i++) {
        var from = curve[i - 1], to = curve[i];
        if (temp <= from[0]) return from[1];
        if (temp > to[0]) continue;
        if (to[0] === from[0]) return to[1];
        return Math.round(from[1] + (temp - from[0]) / (to[0] - from[0]) * (to[1] - from[1]));
    }
    return 100;
}
