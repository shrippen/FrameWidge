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

    function load() {
        Api.get("Config", function(ok, data) {
            if (!ok || !data) return;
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
        Api.setConfig(patch, function(ok, data, error) {
            report(ok, error);
            // Refused: the page shows the edit; make load() hand out the real values again.
            if (!ok) json = "";
            load();
            if (callback) callback(ok);
        });
    }
}
