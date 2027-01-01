import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "Kante"
import "KantePlasma"

// Rarely used settings, closed until the head is pressed.
//
//   [> Advanced]  hysteresis, step size, polling
ColumnLayout {
    id: section
    spacing: Kirigami.Units.smallSpacing

    // Names what is inside.
    property string summary: ""
    property bool open: false
    default property alias content: body.data

    RowLayout {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        KantePlasmaButton {
            objectName: "advancedToggle"
            emphasis: KantePlasmaButton.Emphasis.Quiet
            flat: true
            icon.name: section.open ? "arrow-down" : "arrow-right"
            text: i18n("Advanced")
            Accessible.name: i18n("Advanced: %1", section.summary)
            Accessible.checkable: true
            Accessible.checked: section.open
            onClicked: section.open = !section.open
            // Buttons take Space by themselves, not Enter.
            Keys.onReturnPressed: clicked()
            Keys.onEnterPressed: clicked()
        }

        // Beside the button, not in it: it wraps, a button would widen the page.
        PlasmaComponents.Label {
            objectName: "advancedSummary"
            Layout.fillWidth: true
            Layout.preferredWidth: 0
            wrapMode: Text.WordWrap
            opacity: 0.7
            text: section.summary
            Accessible.ignored: true // in the button's name

            TapHandler { onTapped: section.open = !section.open }
        }
    }

    ColumnLayout {
        id: body
        Layout.fillWidth: true
        visible: section.open
        spacing: Kirigami.Units.smallSpacing
    }
}
