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
    // The entries the actions stand for. A poll that changes nothing keeps
    // them, or an open menu would lose its entries.
    property string shownJson: "[]"

    onEntriesChanged: refresh()
    Component.onCompleted: refresh()

    function refresh() {
        var json = JSON.stringify(entries);
        if (json === shownJson) { return; }
        shownJson = json;

        // Destroyed only once Plasma has let go of them.
        var old = actions;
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
                action.checked = !!entry.checked;
                contextMenu.run(entry);
            }
        }
    }
}
