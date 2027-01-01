import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "Kante"

import "js/UiMemory.js" as UiMemory

// The time window of the Sensors tab, one button per choice.
RowLayout {
    id: choice

    property int minutes: UiMemory.DEFAULT_MINUTES

    signal picked(int minutes)

    spacing: Kirigami.Units.smallSpacing

    PlasmaComponents.Label { text: i18n("Window:") }

    KanteSegmented {
        id: segmented
        visible: KanteStyle.active
        model: UiMemory.HISTORY_MINUTES.map(function(m) { return i18n("%1 min", m); })
        onActivated: function(index) { choice.picked(UiMemory.HISTORY_MINUTES[index]); }
    }

    // A Binding: KanteSegmented assigns currentIndex itself on a click.
    Binding {
        target: segmented
        property: "currentIndex"
        value: UiMemory.HISTORY_MINUTES.indexOf(choice.minutes)
    }

    Repeater {
        model: UiMemory.HISTORY_MINUTES
        PlasmaComponents.Button {
            required property int modelData
            visible: !KanteStyle.active
            text: i18n("%1 min", modelData)
            checkable: true
            autoExclusive: true
            checked: choice.minutes === modelData
            onClicked: choice.picked(modelData)
        }
    }

    Item { Layout.fillWidth: true }
}
