import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "Kante"
import "KantePlasma"
import "js/Presets.js" as Presets

// The fan curve presets at the top of the Fan page: which one runs, load, save,
// delete with undo. The page stores them and applies the loaded one.
//
//   Preset [list v] active            [Save…] [x]
//   Preset "X" deleted                   [Undo]    (for undoMs)
ColumnLayout {
    id: fanPresets
    spacing: Kirigami.Units.smallSpacing

    property var presets: []
    // Fan mode and curve of all fans: they tell which preset runs.
    property string mode: "disabled"
    property var curve: null
    property var activities: [] // [{id, name}]
    property string currentActivityId: ""
    property int undoMs: 8000

    // Last chosen or seen running; stays when the curve is changed afterwards.
    property string chosenName: ""
    readonly property int runningIndex: Presets.running(presets, mode, curve, chosenName)
    // The preset in the list, -1 for none.
    readonly property int selectedIndex: runningIndex >= 0 ? runningIndex : Presets.indexOf(presets, chosenName)
    // { preset, index } as it was, while it can be restored.
    property var deleted: null

    signal loadRequested(int index)
    // The user changed the list; `updated` is the new one.
    signal edited(var updated)

    // Later: the page sets a curve field by field, and a half-set one may match another.
    onRunningIndexChanged: Qt.callLater(remember)
    onPresetsChanged: Qt.callLater(remember)

    function remember() {
        if (runningIndex >= 0) chosenName = presets[runningIndex].name;
    }

    function choose(index) {
        if (index >= 0 && index < presets.length) chosenName = presets[index].name;
    }

    // activityId: one of `activities` or ""; powerSource: one of Presets.SOURCES.
    function save(name, activityId, powerSource) {
        var preset = {
            name: name,
            curve: curve,
            activity_id: activityId || "",
            power_source: powerSource || null
        };
        chosenName = name;
        edited(Presets.saved(presets, preset));
    }

    function remove(index) {
        if (index < 0 || index >= presets.length) return;
        deleted = { preset: presets[index], index: index };
        chosenName = "";
        edited(Presets.without(presets, index));
        undoTimer.restart();
    }

    function undo() {
        var back = deleted;
        if (!back) return;
        deleted = null;

        var updated = Presets.restored(presets, back.preset, back.index);
        if (updated === presets) return;
        chosenName = back.preset.name;
        edited(updated);
    }

    function powerSourceLabel(source) {
        if (source === "ac") return i18n("Plugged in");
        if (source === "battery") return i18n("On battery");
        return "";
    }

    function activityNameFor(activityId) {
        var activity = activities.find(function(a) { return a.id === activityId; });
        return activity ? activity.name : "";
    }

    // Name and what applies it by itself, e.g. "Quiet  (→ Home, On battery)".
    function entryText(preset) {
        var tags = [];
        if (preset.activity_id) tags.push(activityNameFor(preset.activity_id));
        if (preset.power_source) tags.push(powerSourceLabel(preset.power_source));
        return tags.length > 0 ? preset.name + "  (→ " + tags.join(", ") + ")" : preset.name;
    }

    Timer {
        id: undoTimer
        interval: fanPresets.undoMs
        onTriggered: fanPresets.deleted = null
    }

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        PlasmaComponents.Label { text: i18n("Preset:") }

        QQC2.ComboBox {
            KanteFieldSkin { control: parent }
            id: presetCombo
            objectName: "presetCombo"
            // Choosing loads: scrolling the page across it must not.
            wheelEnabled: false
            Layout.fillWidth: true
            // Long names elide instead of widening the page.
            Layout.preferredWidth: Kirigami.Units.gridUnit * 8
            model: fanPresets.presets.map(function(p) { return fanPresets.entryText(p); })
            enabled: fanPresets.presets.length > 0
            // The name alone: what applies it is listed in the open box.
            displayText: currentIndex >= 0 && currentIndex < fanPresets.presets.length
                         ? fanPresets.presets[currentIndex].name : i18n("(none selected)")
            Accessible.name: i18n("Preset:")
            onActivated: function(index) {
                fanPresets.choose(index);
                fanPresets.loadRequested(index);
            }

            // Not a binding: the box sets the index itself, also on a new model.
            onModelChanged: currentIndex = fanPresets.selectedIndex
            Component.onCompleted: currentIndex = fanPresets.selectedIndex
        }

        Connections {
            target: fanPresets
            function onSelectedIndexChanged() { presetCombo.currentIndex = fanPresets.selectedIndex; }
        }

        PlasmaComponents.Label {
            objectName: "presetState"
            visible: text !== ""
            opacity: 0.7
            text: {
                if (fanPresets.runningIndex >= 0) return i18nc("fan curve preset", "active");
                if (fanPresets.selectedIndex >= 0 && fanPresets.mode === "curve") return i18nc("fan curve preset", "changed");
                return "";
            }
        }

        KantePlasmaButton {
            objectName: "savePreset"
            text: i18n("Save…")
            onClicked: saveDialog.openFor(fanPresets.presets[fanPresets.selectedIndex] || null)
        }

        KantePlasmaButton {
            objectName: "deletePreset"
            icon.name: "edit-delete"
            enabled: fanPresets.selectedIndex >= 0
            Accessible.name: i18n("Delete preset")
            QQC2.ToolTip.text: i18n("Delete preset")
            QQC2.ToolTip.visible: hovered
            QQC2.ToolTip.delay: 500
            onClicked: fanPresets.remove(fanPresets.selectedIndex)
        }
    }

    RowLayout {
        objectName: "undoLine"
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing
        // Gone too once the name is back: a new preset, or a refused delete.
        visible: fanPresets.deleted !== null && Presets.indexOf(fanPresets.presets, fanPresets.deleted.preset.name) < 0

        PlasmaComponents.Label {
            objectName: "undoText"
            Layout.fillWidth: true
            elide: Text.ElideRight
            text: fanPresets.deleted ? i18n("Preset “%1” deleted", fanPresets.deleted.preset.name) : ""
        }

        KantePlasmaButton {
            objectName: "undoDelete"
            icon.name: "edit-undo"
            text: i18n("Undo")
            onClicked: fanPresets.undo()
        }
    }

    PlasmaComponents.Label {
        objectName: "activityLine"
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.fillWidth: true
        elide: Text.ElideRight
        visible: fanPresets.currentActivityId.length > 0 && fanPresets.activities.length > 1
        text: i18n("Current activity: %1", fanPresets.activityNameFor(fanPresets.currentActivityId) || i18n("(unnamed)"))
        opacity: 0.6
        font.pointSize: Kirigami.Theme.smallFont.pointSize
    }

    SavePresetDialog {
        id: saveDialog
        activities: fanPresets.activities
        onSave: function(name, activityId, powerSource) { fanPresets.save(name, activityId, powerSource); }
    }
}
