import QtQuick
import org.kde.plasma.core as PlasmaCore

import "js/ContextMenu.js" as ContextMenu
import "js/Presets.js" as Presets

// The widget's entries in the right-click menu (js/ContextMenu.js says which),
// as `actions` for Plasmoid.contextualActions.
QtObject {
    id: contextMenu // not "menu": an Action has a property of that name

    property var config: null  // the service's settings; null until read
    property var battery: null // Power().battery
    property var actions: []

    signal saveRequested(var patch)
    signal fullChargeRequested(bool on)

    readonly property var entries: ContextMenu.entries(config, battery)
    onEntriesChanged: refresh()
    Component.onCompleted: refresh()

    // Opening the menu asks the service, and the answer comes while it is
    // open: the same kinds of entries keep their actions, or it would empty.
    function refresh() {
        var old = actions;
        var same = old.length === entries.length && old.every(function(action, i) { return action.entry.kind === entries[i].kind; });
        if (same) {
            old.forEach(function(action, i) { action.entry = entries[i]; });
            return;
        }

        actions = entries.map(function(entry) { return maker.createObject(contextMenu, { entry: entry }); });
        old.forEach(function(action) { action.destroy(); });
    }

    function label(entry) {
        switch (entry.kind) {
        case "mode":
            if (entry.name === "manual") { return i18n("Fan: Manual (%1%)", entry.duty); }
            return entry.name === "curve" ? i18n("Fan: Curve") : i18n("Fan: Auto");
        case "preset": return i18n("Preset “%1”", entry.name);
        case "fullCharge": return entry.running ? i18n("Cancel full charge") : i18n("Charge full once");
        default: return "";
        }
    }

    function run(entry) {
        switch (entry.kind) {
        case "mode":
            saveRequested({ fan: { mode: entry.name } });
            break;
        case "preset":
            saveRequested(Presets.patch(config.fan.presets[entry.index]));
            break;
        case "fullCharge":
            fullChargeRequested(!entry.running);
            break;
        }
    }

    readonly property Component maker: Component {
        PlasmaCore.Action {
            id: action
            required property var entry
            text: contextMenu.label(entry)
            isSeparator: entry.kind === "separator"
            enabled: entry.enabled !== false
            checkable: entry.checked !== undefined
            checked: !!entry.checked
            onTriggered: function() {
                // A click flips the mark by itself; the service's answer sets it.
                action.checked = Qt.binding(function() { return !!action.entry.checked; });
                contextMenu.run(entry);
            }
        }
    }
}
