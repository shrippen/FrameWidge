.pragma library

// Readable names of the sensors the service reports (service/src/sensors.rs)
// and of the older framework_tool names. Unknown ones keep their raw name.

// i18n: the caller's; a library has none of its own.
function known(i18n) {
    var cpu = i18n("CPU");
    var board = i18n("Mainboard");
    var nearCpu = i18n("Near the CPU");
    var ram = i18n("RAM");
    return {
        "cpu@4c": cpu,
        "APU": cpu,
        "PECI": cpu,
        "peci-temp": cpu,
        "local_f75303@4d": board,
        "F75303_Local": board,
        "local_f75397@4c": board,
        "cpu_f75303@4d": nearCpu,
        "F75303_CPU": nearCpu,
        "ddr_f75303@4d": ram,
        "F75303_DDR": ram,
        "Battery": i18n("Battery"),
        "gpu@4d": i18n("GPU")
    };
}

// { raw name: shown name } for `names`. Two with the same readable name get
// the raw one added: "CPU (PECI)".
function labels(names, i18n) {
    var table = known(i18n);
    var count = {};
    var i;
    for (i = 0; i < names.length; i++) {
        var text = table.hasOwnProperty(names[i]) ? table[names[i]] : names[i];
        count[text] = (count[text] || 0) + 1;
    }

    var out = {};
    for (i = 0; i < names.length; i++) {
        var name = names[i];
        var label = table.hasOwnProperty(name) ? table[name] : name;
        out[name] = count[label] > 1 && label !== name ? label + " (" + name + ")" : label;
    }
    return out;
}
