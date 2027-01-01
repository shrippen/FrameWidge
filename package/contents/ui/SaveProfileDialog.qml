import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "Kante"
import "KantePlasma"
import "js/Presets.js" as Presets

// Asks for the name under which the current state is kept as a profile.
QQC2.Dialog {
    id: saveProfileDialog
    title: i18n("Save Profile")
    modal: true
    // Own buttons: Save waits for a name.
    standardButtons: QQC2.Dialog.NoButton

    // The saved ones: a name among them is overwritten.
    property var profiles: []
    readonly property string name: nameField.text.trim()

    signal save(string name)

    function openFor(suggestion) {
        nameField.text = suggestion;
        open();
    }

    // Kante look of the dialog (nothing in the System style).
    readonly property QtObject kanteSkin: KanteDialogSkin { dialog: saveProfileDialog }

    onOpened: nameField.forceActiveFocus()
    onAccepted: save(name)

    function confirm() {
        if (name !== "") {
            accept();
        }
    }

    ColumnLayout {
        spacing: Kirigami.Units.smallSpacing

        PlasmaComponents.Label {
            text: i18n("Saves the fan settings, power profile and charge limit of now under this name.")
            wrapMode: Text.WordWrap
            Layout.preferredWidth: Kirigami.Units.gridUnit * 16
            opacity: 0.7
        }

        QQC2.TextField {
            KanteFieldSkin { control: parent }
            id: nameField
            objectName: "profileName"
            Layout.fillWidth: true
            placeholderText: i18n("Profile name")
            onAccepted: saveProfileDialog.confirm()
        }

        PlasmaComponents.Label {
            objectName: "overwriteHint"
            Layout.fillWidth: true
            Layout.preferredWidth: Kirigami.Units.gridUnit * 16
            visible: Presets.indexOf(saveProfileDialog.profiles, saveProfileDialog.name) >= 0
            wrapMode: Text.WordWrap
            text: i18n("A profile of this name exists and is overwritten.")
        }

        RowLayout {
            Layout.alignment: Qt.AlignRight
            spacing: Kirigami.Units.smallSpacing

            KantePlasmaButton {
                objectName: "confirmProfile"
                icon.name: "document-save"
                text: i18n("Save")
                enabled: saveProfileDialog.name !== ""
                onClicked: saveProfileDialog.confirm()
            }
            KantePlasmaButton {
                objectName: "cancelProfile"
                icon.name: "dialog-cancel"
                text: i18n("Cancel")
                onClicked: saveProfileDialog.reject()
            }
        }
    }
}
