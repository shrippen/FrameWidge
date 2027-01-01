import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "KantePlasma"
import "js/Presets.js" as Presets
import "js/Profiles.js" as Profiles

// Profiles tab: fans, power profile and charge limit under one name, and the
// system's power profile below.
//
//   [ Quiet                      ] [x]
//     Curve “Quiet” · Power Saver · Limit 80%
//   [ Render · active            ] [x]
//   Profile “Travel” deleted   [Undo]    (for undoMs)
//   [+ Save current state…]
//   AC, power profile (PowerProfilePicker)
ColumnLayout {
    id: profilesPage
    spacing: Kirigami.Units.smallSpacing

    property int undoMs: 8000

    readonly property var config: root.configData
    readonly property var power: root.powerData ? root.powerData.profile : null
    // The saved ones; undefined from a service without profiles.
    property var profiles: undefined
    readonly property bool supported: profiles !== undefined

    // Last applied or saved: it wins among equal ones.
    property string chosenName: ""
    readonly property int activeIndex: Profiles.active(profiles, config, power ? power.active : null, chosenName)
    // A profile is on its way to the service: no second one meanwhile.
    property bool applying: false
    // { profile, index } as it was, while it can be restored.
    property var deleted: null

    onConfigChanged: seed()
    Component.onCompleted: seed()

    // Only on a change: new rows would take the keyboard focus away.
    function seed() {
        var next = config ? config.profiles : undefined;
        if (JSON.stringify(next) !== JSON.stringify(profiles)) {
            profiles = next;
        }
    }

    function store(updated) {
        profiles = updated;
        root.saveConfig({ profiles: updated });
    }

    // Fans and charge limit first; only once they are saved the power profile.
    function apply(profile) {
        if (applying) {
            return;
        }
        applying = true;
        chosenName = profile.name;

        root.saveConfig(Profiles.patch(profile), function(ok) {
            var target = ok ? Profiles.powerTarget(profile, profilesPage.power) : "";
            if (target === "") {
                profilesPage.applying = false;
                return;
            }
            root.setPowerProfile(target, function() { profilesPage.applying = false; });
        });
    }

    function save(name) {
        chosenName = name;
        store(Profiles.saved(profiles, Profiles.snapshot(name, config, power ? power.active : null)));
    }

    function remove(index) {
        deleted = { profile: profiles[index], index: index };
        store(Profiles.without(profiles, index));
        undoTimer.restart();
    }

    function undo() {
        var back = deleted;
        if (!back) {
            return;
        }
        deleted = null;

        var updated = Profiles.restored(profiles, back.profile, back.index);
        if (updated !== profiles) {
            store(updated);
        }
    }

    // One part of Profiles.summary() in words.
    function partText(part) {
        switch (part.kind) {
        case "auto":
            return i18n("Auto");
        case "manual":
            return part.duty === null ? i18n("Manual") : i18n("Manual %1%", part.duty);
        case "preset":
            return i18n("Curve “%1”", part.name);
        case "custom":
            return i18n("Custom curve");
        case "curve":
            return i18n("Curve");
        case "power":
            return powerPicker.profileLabel(part.name);
        default:
            return i18n("Limit %1%", part.pct);
        }
    }

    function summaryText(profile) {
        var presets = config && config.fan ? config.fan.presets : [];
        return Profiles.summary(profile, presets).map(partText).join(" · ");
    }

    Timer {
        id: undoTimer
        interval: profilesPage.undoMs
        onTriggered: profilesPage.deleted = null
    }

    // A service from before profiles, or none yet saved.
    PlasmaComponents.Label {
        objectName: "profilesHint"
        Layout.fillWidth: true
        Layout.preferredWidth: 0
        Layout.margins: Kirigami.Units.largeSpacing
        visible: !!profilesPage.config && (!profilesPage.supported || profilesPage.profiles.length === 0)
        wrapMode: Text.WordWrap
        opacity: 0.7
        text: profilesPage.supported
            ? i18n("A profile keeps fan settings, power profile and charge limit under one name and switches all three at once.")
            : i18n("Profiles need the new service.")
    }

    Repeater {
        id: list
        model: Profiles.rows(profilesPage.profiles, profilesPage.deleted)

        ColumnLayout {
            id: line
            required property var modelData
            readonly property var profile: modelData.profile
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            Layout.rightMargin: Kirigami.Units.smallSpacing

            RowLayout {
                Layout.fillWidth: true
                visible: line.profile !== null
                spacing: Kirigami.Units.smallSpacing

                ProfileRow {
                    objectName: "profileRow"
                    Layout.fillWidth: true
                    // Long texts elide instead of widening the page.
                    Layout.preferredWidth: 0
                    name: line.profile ? line.profile.name : ""
                    summary: line.profile ? profilesPage.summaryText(line.profile) : ""
                    active: line.modelData.index === profilesPage.activeIndex
                    onClicked: profilesPage.apply(line.profile)
                }

                // Beside the row, not in it: a click on it must not apply.
                KantePlasmaButton {
                    objectName: "deleteProfile"
                    icon.name: "edit-delete"
                    Accessible.name: line.profile ? i18n("Delete profile “%1”", line.profile.name) : ""
                    QQC2.ToolTip.text: i18n("Delete profile")
                    QQC2.ToolTip.visible: hovered
                    QQC2.ToolTip.delay: 500
                    onClicked: profilesPage.remove(line.modelData.index)
                }
            }

            UndoLine {
                objectName: "profileUndoLine"
                Layout.fillWidth: true
                visible: line.profile === null
                text: profilesPage.deleted ? i18n("Profile “%1” deleted", profilesPage.deleted.profile.name) : ""
                onUndo: profilesPage.undo()
            }
        }
    }

    KantePlasmaButton {
        objectName: "saveProfile"
        Layout.leftMargin: Kirigami.Units.smallSpacing
        visible: profilesPage.supported
        icon.name: "list-add"
        text: i18n("Save current state…")
        onClicked: {
            var last = Presets.indexOf(profilesPage.profiles, profilesPage.chosenName);
            saveDialog.openFor(last >= 0 ? profilesPage.chosenName : "");
        }
    }

    Kirigami.Separator {
        Layout.fillWidth: true
        Layout.topMargin: Kirigami.Units.smallSpacing
    }

    PowerProfilePicker {
        id: powerPicker
        Layout.fillWidth: true
        // A choice now would be overwritten by the profile on its way.
        enabled: !profilesPage.applying
    }

    Item { Layout.fillHeight: true }

    SaveProfileDialog {
        id: saveDialog
        objectName: "saveProfileDialog"
        profiles: profilesPage.profiles || []
        onSave: function(name) { profilesPage.save(name); }
    }
}
