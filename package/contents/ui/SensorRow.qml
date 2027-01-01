import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "Kante"

// A sensor in the list under the chart: color, name, range over the window and
// the current value. Click, Space or Enter ask to switch its line (`clicked`).
QQC2.AbstractButton {
    id: row

    property string label: ""
    property string rawName: ""
    property color dotColor
    property bool shown: true  // its line is drawn; the row is pale otherwise
    property var stats: null   // { min, max, last } or null
    property var current       // live reading; the last sample without one

    readonly property var shownValue: current !== undefined ? current : (stats ? stats.last : undefined)
    readonly property string rangeText: stats ? i18n("min %1 · max %2", Math.round(stats.min), Math.round(stats.max)) : ""
    readonly property string valueText: shownValue !== undefined ? i18n("%1 °C", Math.round(shownValue)) : "—"

    focusPolicy: Qt.StrongFocus
    activeFocusOnTab: true
    padding: Kirigami.Units.smallSpacing / 2
    leftPadding: Kirigami.Units.smallSpacing
    rightPadding: Kirigami.Units.smallSpacing

    Keys.onReturnPressed: clicked()
    Keys.onEnterPressed: clicked()

    Accessible.role: Accessible.CheckBox
    Accessible.name: [label, valueText, rangeText].filter(function(t) { return t !== ""; }).join(", ")
    Accessible.checkable: true
    Accessible.checked: shown
    Accessible.onPressAction: clicked()
    Accessible.onToggleAction: clicked()

    QQC2.ToolTip.text: rawName
    QQC2.ToolTip.visible: hovered || visualFocus
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay

    background: Rectangle {
        color: "transparent"
        radius: KanteStyle.active ? 0 : Kirigami.Units.cornerRadius
        border.width: 1
        border.color: {
            if (row.visualFocus) return KanteStyle.focusColor;
            return row.hovered ? Kirigami.Theme.disabledTextColor : "transparent";
        }
    }

    contentItem: RowLayout {
        spacing: Kirigami.Units.smallSpacing
        opacity: row.shown ? 1 : 0.4

        Rectangle {
            Layout.preferredWidth: Kirigami.Units.gridUnit / 2
            Layout.preferredHeight: width
            radius: KanteStyle.active ? 0 : width / 2
            color: row.dotColor
            Accessible.ignored: true // decorative; the row's name says which sensor
        }
        PlasmaComponents.Label {
            Layout.fillWidth: true
            text: row.label
            elide: Text.ElideRight
            Accessible.ignored: true
        }
        PlasmaComponents.Label {
            text: row.rangeText
            opacity: 0.7
            font.pointSize: Kirigami.Theme.smallFont.pointSize
            Accessible.ignored: true
        }
        PlasmaComponents.Label {
            Layout.minimumWidth: Kirigami.Units.gridUnit * 2.5
            horizontalAlignment: Text.AlignRight
            text: row.valueText
            font.bold: true
            Accessible.ignored: true
        }
    }
}
