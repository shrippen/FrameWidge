import QtQuick

import org.kde.activities as Activities

// Loads the fan curve preset tagged with the Plasma activity one changes to.
// main.qml creates it, so it works with the popup never opened.
//
//   activity changes -> preset for it? -> switched(index, patch) -> saveConfig
//
// Only a change counts: the first activity reported (login, restart of
// Plasma) leaves the settings as they are.
QtObject {
    id: activityPresets

    // The service's settings (ServiceConfig.values); null until read.
    property var config: null
    // Tests put a ListModel here.
    property var activityModel: Activities.ActivityModel {}

    property var activities: [] // [{id, name}]
    property string currentActivityId: ""
    // Changed to, but its preset not loaded yet: the settings were not there.
    property string pendingId: ""

    // index: of the preset in fan.presets; patch: for SetConfig.
    signal switched(int index, var patch)

    onConfigChanged: loadPending()

    function activate(id) {
        if (!id || id === currentActivityId) return;
        var isFirst = currentActivityId === "";
        currentActivityId = id;
        if (isFirst) return;
        pendingId = id;
        loadPending();
    }

    function loadPending() {
        if (!pendingId || !config || !config.fan) return;
        var presets = config.fan.presets || [];
        var index = presets.findIndex(function(p) { return p.activity_id === pendingId; });
        pendingId = "";
        if (index < 0) return;

        // null, not left out: the service merges patches, a missing key keeps the old rate.
        var curve = Object.assign({ rate_limit_down_pct_per_step: null }, presets[index].curve);
        switched(index, { fan: { mode: "curve", curve: curve } });
    }

    // Verified against a live session: the roles "id", "name" and "current" of
    // ActivityModel match org.kde.ActivityManager's D-Bus answers.
    readonly property Instantiator watcher: Instantiator {
        model: activityPresets.activityModel
        delegate: QtObject {
            readonly property string activityId: model.id
            readonly property string activityName: model.name
            readonly property bool isCurrent: model.current
            onIsCurrentChanged: if (isCurrent) activityPresets.activate(activityId)
            Component.onCompleted: if (isCurrent) activityPresets.activate(activityId)
        }
        onObjectAdded: activityPresets.listActivities()
        onObjectRemoved: activityPresets.listActivities()
    }

    function listActivities() {
        var list = [];
        for (var i = 0; i < watcher.count; i++) {
            var obj = watcher.objectAt(i);
            if (obj) list.push({ id: obj.activityId, name: obj.activityName || i18n("(unnamed activity)") });
        }
        activities = list;
    }
}
