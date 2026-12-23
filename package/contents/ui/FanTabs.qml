import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.kirigami as Kirigami

import "Kante"
import "KantePlasma"
import "js/PerFan.js" as PerFan

// Which fan the settings below are for, and whether it has its own.
ColumnLayout {
    id: fanTabs
    spacing: Kirigami.Units.smallSpacing

    property var names: []
    property int current: PerFan.ALL
    // The current fan has its own settings.
    property bool own: false

    signal picked(int fan)
    signal ownToggled(bool own)

    Flow {
        Layout.fillWidth: true
        spacing: Kirigami.Units.smallSpacing

        Repeater {
            model: [i18n("All")].concat(fanTabs.names)

            QQC2.RadioButton {
                KanteCheckSkin { control: parent; shape: KanteCheckSkin.Shape.Radio }
                readonly property int fan: index === 0 ? PerFan.ALL : index - 1
                objectName: "fanTab" + fan
                text: modelData
                checked: fanTabs.current === fan
                onClicked: fanTabs.picked(fan)
            }
        }
    }

    QQC2.CheckBox {
        KanteCheckSkin { control: parent }
        objectName: "ownSettings"
        visible: fanTabs.current !== PerFan.ALL
        text: i18n("Own settings for this fan")
        checked: fanTabs.own
        onToggled: fanTabs.ownToggled(checked)
    }
}
