import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "Kante"

// Hysteresis, rate limits and poll of a fan curve: label | spin box pairs.
GridLayout {
    id: settings

    property int hysteresisC: 0
    property int rateLimitPctPerStep: 100
    property bool rateLimitDownEnabled: false
    property int rateLimitDownPctPerStep: 100
    property int pollMs: 0
    property bool pollShown: true

    // The user changed a value; `name` is the property's, here and on the Fan page.
    signal edited(string name, var value)

    columns: 2
    columnSpacing: Kirigami.Units.largeSpacing
    rowSpacing: Kirigami.Units.smallSpacing

    PlasmaComponents.Label { text: i18n("Hysteresis (°C):") }
    QQC2.SpinBox {
        KanteFieldSkin { control: parent }
        from: 0
        to: 20
        value: settings.hysteresisC
        editable: true
        onValueModified: settings.edited("hysteresisC", value)
    }

    PlasmaComponents.Label { text: i18n("Rate limit (%/step):") }
    QQC2.SpinBox {
        KanteFieldSkin { control: parent }
        from: 1
        to: 100
        value: settings.rateLimitPctPerStep
        editable: true
        onValueModified: settings.edited("rateLimitPctPerStep", value)
    }

    QQC2.CheckBox {
        KanteCheckSkin { control: parent }
        text: i18n("Separate down rate:")
        checked: settings.rateLimitDownEnabled
        onToggled: settings.edited("rateLimitDownEnabled", checked)
    }
    QQC2.SpinBox {
        KanteFieldSkin { control: parent }
        from: 1
        to: 100
        value: settings.rateLimitDownPctPerStep
        enabled: settings.rateLimitDownEnabled
        editable: true
        onValueModified: settings.edited("rateLimitDownPctPerStep", value)
    }

    PlasmaComponents.Label {
        visible: settings.pollShown
        text: i18n("Poll (ms):")
    }
    QQC2.SpinBox {
        objectName: "pollField"
        visible: settings.pollShown
        KanteFieldSkin { control: parent }
        from: 100
        to: 10000
        stepSize: 100
        value: settings.pollMs
        editable: true
        onValueModified: settings.edited("pollMs", value)
    }
}
