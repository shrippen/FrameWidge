import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "KantePlasma"

// What was deleted, with the way back. The caller decides how long it shows.
//
//   Preset "X" deleted   [Undo]
RowLayout {
    id: line
    spacing: Kirigami.Units.smallSpacing

    property string text: ""

    signal undo()

    PlasmaComponents.Label {
        objectName: "undoText"
        Layout.fillWidth: true
        // Long names elide instead of widening the page.
        Layout.preferredWidth: 0
        elide: Text.ElideRight
        text: line.text
    }

    KantePlasmaButton {
        objectName: "undoDelete"
        icon.name: "edit-undo"
        text: i18n("Undo")
        onClicked: line.undo()
    }
}
