import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami

ColumnLayout {
    id: offlineRoot
    spacing: Kirigami.Units.largeSpacing

    Layout.fillWidth: true
    Layout.fillHeight: true
    Layout.margins: Kirigami.Units.largeSpacing

    OfflineText { id: hint }

    Item { Layout.fillHeight: true }

    Kirigami.Icon {
        Layout.alignment: Qt.AlignHCenter
        width: Kirigami.Units.iconSizes.huge
        height: width
        source: hint.reason === OfflineText.Reason.Unreachable ? "network-disconnect" : "dialog-warning"
        opacity: 0.6
    }

    PlasmaExtras.Heading {
        Layout.alignment: Qt.AlignHCenter
        level: 3
        text: hint.title
    }

    PlasmaComponents.Label {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignHCenter
        opacity: 0.7
        text: hint.text
    }

    // Install (or update) command
    ColumnLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        visible: hint.showInstall
        spacing: Kirigami.Units.smallSpacing

        PlasmaComponents.Label {
            Layout.fillWidth: true
            font.bold: true
            text: hint.installLabel
        }

        QQC2.TextArea {
            id: installCmd
            Layout.fillWidth: true
            readOnly: true
            wrapMode: TextEdit.WrapAnywhere
            font.family: "monospace"
            text: hint.installCommand
            background: Rectangle {
                color: Kirigami.Theme.alternateBackgroundColor
                radius: 4
            }
        }

        PlasmaComponents.Button {
            Layout.alignment: Qt.AlignRight
            icon.name: "edit-copy"
            text: i18n("Copy")
            onClicked: {
                installCmd.selectAll();
                installCmd.copy();
                installCmd.deselect();
            }
        }
    }

    // Start hint
    ColumnLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        visible: hint.showStart
        spacing: Kirigami.Units.smallSpacing

        PlasmaComponents.Label {
            Layout.fillWidth: true
            font.bold: true
            text: hint.startLabel
        }

        QQC2.TextArea {
            Layout.fillWidth: true
            readOnly: true
            font.family: "monospace"
            text: hint.startCommand
            wrapMode: TextEdit.WrapAnywhere
            background: Rectangle {
                color: Kirigami.Theme.alternateBackgroundColor
                radius: 4
            }
        }
    }

    Item { Layout.fillHeight: true }
}
