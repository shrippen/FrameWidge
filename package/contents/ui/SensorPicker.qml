import QtQuick
import QtQuick.Controls as QQC2
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "Kante"

// One check box per sensor, in as many rows as the names need.
Flow {
    id: picker

    property var sensors: []
    property var selected: []

    // The user changed the choice; `names` is the new one.
    signal picked(var names)

    spacing: Kirigami.Units.smallSpacing

    PlasmaComponents.Label {
        text: i18n("Sensors:")
        // In line with the boxes of the first row.
        height: boxes.count > 0 ? boxes.itemAt(0).height : implicitHeight
        verticalAlignment: Text.AlignVCenter
    }

    Repeater {
        id: boxes
        model: picker.sensors
        QQC2.CheckBox {
            KanteCheckSkin { control: parent }
            text: modelData
            checked: picker.selected.indexOf(modelData) >= 0
            onToggled: {
                var names = picker.selected.filter(function(name) { return name !== modelData; });
                if (checked) names.push(modelData);
                picker.picked(names);
            }
        }
    }
}
