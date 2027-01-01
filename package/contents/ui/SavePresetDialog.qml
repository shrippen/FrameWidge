import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "Kante"
import "js/Presets.js" as Presets

// Asks for the name of a fan curve preset and when it applies by itself.
QQC2.Dialog {
    id: savePresetDialog
    title: i18n("Save Fan Curve Preset")
    modal: true
    standardButtons: QQC2.Dialog.Save | QQC2.Dialog.Cancel

    property var activities: [] // [{id, name}]

    // activityId: one of `activities` or ""; powerSource: one of Presets.SOURCES.
    signal save(string name, string activityId, string powerSource)

    // Starts with the name and tags of `preset`, null for a new one.
    function openFor(preset) {
        presetNameField.text = preset ? preset.name : "";

        // Index 0 is "(none)", so offset by one.
        var activity = preset ? preset.activity_id : "";
        activityCombo.currentIndex = activities.findIndex(function(a) { return a.id === activity; }) + 1;

        var source = preset ? preset.power_source : "";
        powerSourceCombo.currentIndex = Math.max(0, Presets.SOURCES.indexOf(source || ""));
        open();
    }

    // Kante look of the dialog (nothing in the System style).
    readonly property QtObject kanteSkin: KanteDialogSkin { dialog: savePresetDialog }

    onAccepted: {
        if (presetNameField.text.length === 0) return;
        var activityId = activityCombo.currentIndex > 0 ? activities[activityCombo.currentIndex - 1].id : "";
        save(presetNameField.text, activityId, Presets.SOURCES[powerSourceCombo.currentIndex]);
    }

    ColumnLayout {
        spacing: Kirigami.Units.smallSpacing

        PlasmaComponents.Label {
            text: i18n("Saves the current curve, hysteresis, rate limit, and sensor selection under this name.")
            wrapMode: Text.WordWrap
            Layout.preferredWidth: Kirigami.Units.gridUnit * 16
            opacity: 0.7
        }

        QQC2.TextField {
            KanteFieldSkin { control: parent }
            id: presetNameField
            objectName: "presetName"
            Layout.fillWidth: true
            placeholderText: i18n("Preset name")
            onAccepted: savePresetDialog.accept()
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Label { text: i18n("Auto-apply on activity:") }

            QQC2.ComboBox {
                KanteFieldSkin { control: parent }
                id: activityCombo
                Layout.fillWidth: true
                model: [i18n("(none)")].concat(savePresetDialog.activities.map(function(a) { return a.name || i18n("(unnamed activity)"); }))
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Label {
                text: i18n("Auto-apply on power source:")
                HoverHandler { id: powerSourceHover }
                QQC2.ToolTip.visible: powerSourceHover.hovered
                QQC2.ToolTip.delay: 500
                QQC2.ToolTip.text: i18n("The service switches to this preset when the laptop is plugged in or unplugged, also while the widget is closed.")
            }

            QQC2.ComboBox {
                KanteFieldSkin { control: parent }
                id: powerSourceCombo
                Layout.fillWidth: true
                model: [i18n("(none)"), i18n("Plugged in"), i18n("On battery")]
            }
        }
    }
}
