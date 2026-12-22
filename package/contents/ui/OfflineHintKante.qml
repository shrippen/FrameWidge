import QtQuick
import QtQuick.Layouts

import "Kante"
import "KantePlasma"

// Service-unreachable / outdated / framework_tool-missing state in the Kante styles
// (KanteEmptyState). OfflineHint.qml is its counterpart in the System style.
ColumnLayout {
    // Anchors, not Layout.*: the Loader that holds this ignores them.
    anchors.fill: parent
    anchors.margins: KanteStyle.unit(12)

    OfflineText { id: hint }

    Item { Layout.fillHeight: true }

    KanteEmptyState {
        Layout.fillWidth: true
        title: hint.title
        text: hint.text
    }

    // Install (or update) command
    ColumnLayout {
        Layout.fillWidth: true
        visible: hint.showInstall
        spacing: KanteStyle.unit(8)

        KantePlasmaHeading {
            Layout.fillWidth: true
            level: 4
            text: hint.installLabel
        }

        KanteCommandBox {
            Layout.fillWidth: true
            text: hint.installCommand
            copyText: i18n("Copy")
            copiedText: i18n("Copied")
        }
    }

    // Start command
    ColumnLayout {
        Layout.fillWidth: true
        visible: hint.showStart
        spacing: KanteStyle.unit(8)

        KantePlasmaHeading {
            Layout.fillWidth: true
            level: 4
            text: hint.startLabel
        }

        KanteCommandBox {
            Layout.fillWidth: true
            text: hint.startCommand
            copyText: i18n("Copy")
            copiedText: i18n("Copied")
        }
    }

    Item { Layout.fillHeight: true }
}
