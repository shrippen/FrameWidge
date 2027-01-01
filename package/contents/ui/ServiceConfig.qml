import QtQuick

import "js/Api.js" as Api

// The service's settings as the pages show them.
QtObject {
    id: serviceConfig

    // Config() as last read; null until the first answer.
    property var values: null

    // `values` as JSON: the pages reseed only on a real change, so an edit
    // waiting for its debounced save is not reset.
    property string json: ""

    // An answer may be older than a change: it was asked for before, or comes
    // while another change is on its way. It would put old values on the page.
    //
    //   save 60 ──► save 70 ──► 60 saved ──► 70 saved ──► load
    //                           (no load)
    property int pendingSaves: 0
    property int changes: 0 // saves sent and answered so far

    function load() {
        // The last save to finish loads.
        if (pendingSaves > 0) return;
        var askedAt = changes;
        Api.get("Config", function(ok, data) {
            if (!ok || !data || askedAt !== changes) return;
            var text = JSON.stringify(data);
            if (text === json) return;
            json = text;
            values = data;
        });
    }

    // Why the last change was refused; "" once one is saved.
    property string saveError: ""

    // Outcome of a change, also of one that is no setting (the power profile).
    function report(ok, error) {
        saveError = ok ? "" : (error || i18n("no reply from the service"));
    }

    // patch: see Api.setConfig; callback(ok)
    function save(patch, callback) {
        pendingSaves++;
        changes++;
        Api.setConfig(patch, function(ok, data, error) {
            pendingSaves--;
            changes++;
            report(ok, error);
            // Hand out the values even if unchanged: a refused edit is still on
            // the page, or the page skipped an answer for it.
            json = "";
            load();
            if (callback) callback(ok);
        });
    }
}
