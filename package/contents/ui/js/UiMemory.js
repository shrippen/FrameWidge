.pragma library

// What the popup remembers across restarts (config/main.xml), checked on the
// way in: a hand-edited config file must not break a page.

// The time windows of the Sensors tab, in minutes.
var HISTORY_MINUTES = [1, 5, 30];
var DEFAULT_MINUTES = 5;

function minutes(stored) {
    return HISTORY_MINUTES.indexOf(stored) >= 0 ? stored : DEFAULT_MINUTES;
}

// The stored tab if the popup has it, else the first.
function tab(stored, count) {
    return stored >= 0 && stored < count ? stored : 0;
}

// A stored StringList as a plain array of its own.
function list(stored) {
    var out = [];
    for (var i = 0; stored && i < stored.length; i++) {
        if (stored[i] !== "") {
            out.push(String(stored[i]));
        }
    }
    return out;
}

// `names` with `name` taken out, or added if it was not in.
function toggle(names, name) {
    var out = names.filter(function(n) { return n !== name; });
    if (out.length === names.length) {
        out.push(name);
    }
    return out;
}
