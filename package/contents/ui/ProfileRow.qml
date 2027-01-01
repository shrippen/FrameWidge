import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "Kante"

// A profile in the list: name, "active" on the one in effect, what it sets.
// Click, Space or Enter ask to apply it (`clicked`).
// An item delegate in the System style, KanteListRow in the Kante styles.
Item {
    id: row

    property string name: ""
    property string summary: ""
    property bool active: false

    readonly property string title: active ? i18nc("profile in effect", "%1 · active", name) : name
    // The one of the two that is shown.
    readonly property Item control: KanteStyle.active ? kanteRow : systemRow

    signal clicked()

    implicitWidth: control.implicitWidth
    implicitHeight: control.implicitHeight

    // Both lines elide; the tooltip has them whole.
    HoverHandler { id: hover }
    QQC2.ToolTip.text: name + "\n" + summary
    QQC2.ToolTip.visible: hover.hovered
    QQC2.ToolTip.delay: Kirigami.Units.toolTipDelay

    KanteListRow {
        id: kanteRow
        anchors.fill: parent
        visible: KanteStyle.active
        density: KanteListRow.Density.Comfortable
        text: row.title
        subtitle: row.summary
        selected: row.active
        onClicked: row.clicked()
        Keys.onEnterPressed: row.clicked()

        Accessible.role: Accessible.Button
        Accessible.onPressAction: row.clicked()
    }

    PlasmaComponents.ItemDelegate {
        id: systemRow
        anchors.fill: parent
        visible: !KanteStyle.active
        focusPolicy: Qt.StrongFocus
        activeFocusOnTab: true
        highlighted: row.active
        onClicked: row.clicked()
        Keys.onReturnPressed: row.clicked()
        Keys.onEnterPressed: row.clicked()

        Accessible.name: row.title
        Accessible.description: row.summary
        Accessible.onPressAction: row.clicked()

        contentItem: ColumnLayout {
            spacing: 0

            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: row.title
                font.bold: true
                elide: Text.ElideRight
                Accessible.ignored: true
            }
            PlasmaComponents.Label {
                Layout.fillWidth: true
                text: row.summary
                opacity: 0.7
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                elide: Text.ElideRight
                Accessible.ignored: true
            }
        }
    }
}
