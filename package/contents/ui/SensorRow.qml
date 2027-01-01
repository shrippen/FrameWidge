import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "Kante"

// A sensor in the list under the chart: color, name, range over the window and
// the current value. Click, Space or Enter ask to switch its line (`clicked`).
// A button in the System style, KanteListRow in the Kante styles.
Item {
    id: row

    property string label: ""
    property string rawName: ""
    property color dotColor
    property bool shown: true  // its line is drawn; else the row is pale, its square empty
    property var stats: null   // { min, max, last } or null
    property var current       // live reading; the last sample without one

    readonly property var shownValue: current !== undefined ? current : (stats ? stats.last : undefined)
    readonly property string rangeText: stats ? i18n("min %1 · max %2", Math.round(stats.min), Math.round(stats.max)) : ""
    readonly property string valueText: shownValue !== undefined ? i18n("%1 °C", Math.round(shownValue)) : "—"
    readonly property string spokenText: [label, valueText, rangeText].filter(function(t) { return t !== ""; }).join(", ")
    // The one of the two that is shown.
    readonly property Item control: KanteStyle.active ? kanteRow : systemRow

    signal clicked()

    implicitWidth: control.implicitWidth
    implicitHeight: control.implicitHeight

    HoverHandler { id: hover }
    QQC2.ToolTip.text: rawName
    QQC2.ToolTip.visible: hover.hovered || control.activeFocus
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay

    KanteListRow {
        id: kanteRow
        anchors.fill: parent
        visible: KanteStyle.active
        density: KanteListRow.Density.Compact
        text: row.label
        meta: row.rangeText
        onClicked: row.clicked()
        Keys.onEnterPressed: row.clicked()

        Accessible.role: Accessible.CheckBox
        Accessible.name: row.spokenText
        Accessible.checkable: true
        Accessible.checked: row.shown
        Accessible.onPressAction: row.clicked()
        Accessible.onToggleAction: row.clicked()

        KanteSwatch {
            size: KanteSwatch.Size.Dense
            swatchColor: row.shown ? row.dotColor : "transparent"
        }
        trailing: Text {
            text: row.valueText
            color: KanteStyle.textColor
            font: KanteStyle.monoFont(KanteStyle.defaultFont.pointSize, true)
            Accessible.ignored: true
        }
    }

    QQC2.AbstractButton {
        id: systemRow
        anchors.fill: parent
        visible: !KanteStyle.active
        focusPolicy: Qt.StrongFocus
        activeFocusOnTab: true
        padding: Kirigami.Units.smallSpacing / 2
        leftPadding: Kirigami.Units.smallSpacing
        rightPadding: Kirigami.Units.smallSpacing
        onClicked: row.clicked()
        Keys.onReturnPressed: row.clicked()
        Keys.onEnterPressed: row.clicked()

        Accessible.role: Accessible.CheckBox
        Accessible.name: row.spokenText
        Accessible.checkable: true
        Accessible.checked: row.shown
        Accessible.onPressAction: row.clicked()
        Accessible.onToggleAction: row.clicked()

        background: Rectangle {
            color: "transparent"
            radius: Kirigami.Units.cornerRadius
            border.width: 1
            border.color: {
                if (systemRow.visualFocus) {
                    return Kirigami.Theme.focusColor;
                }
                return systemRow.hovered ? Kirigami.Theme.disabledTextColor : "transparent";
            }
        }

        contentItem: RowLayout {
            spacing: Kirigami.Units.smallSpacing
            opacity: row.shown ? 1 : 0.4

            Rectangle {
                Layout.preferredWidth: Kirigami.Units.gridUnit / 2
                Layout.preferredHeight: width
                radius: width / 2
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
}
