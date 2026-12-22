import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "Kante"
import "KantePlasma"
import "js/Api.js" as Api

// Starts and shows the service's calibration (service/src/calibration.rs). The service
// drives the fans and hands them back in any case; this only asks how far it is.
QQC2.Dialog {
    id: calibrationDialog
    title: i18n("Fan Calibration")
    modal: true
    standardButtons: QQC2.Dialog.NoButton
    width: Kirigami.Units.gridUnit * 20
    anchors.centerIn: QQC2.Overlay.overlay

    readonly property int pollMs: 500

    property bool running: false
    property real progress: 0
    property int duty: 0
    property string error: ""

    // The service has saved the measured speeds.
    signal calibrationDone()

    // Kante look of the dialog (nothing in the System style).
    readonly property QtObject kanteSkin: KanteDialogSkin { dialog: calibrationDialog }

    onAboutToShow: error = ""
    // Closed in any way (button, Esc, click beside it, the widget removed).
    onClosed: cancel()
    Component.onDestruction: cancel()

    Connections {
        target: root
        // The popup went away: the dialog stays open in it, but nobody sees it.
        function onExpandedChanged() { if (!root.expanded) calibrationDialog.close(); }
    }

    function start() {
        error = "";
        progress = 0;
        duty = 0;
        Api.startCalibration(function(ok, data, message) {
            running = ok;
            if (!ok) {
                error = message;
            } else if (!visible) {
                cancel(); // closed before the answer
            }
        });
    }

    function cancel() {
        if (!running) return;
        running = false;
        Api.cancelCalibration();
    }

    function poll() {
        Api.get("Calibration", function(ok, status, message) {
            if (!running) return;
            if (ok && status && status.state === "running") {
                progress = status.progress_pct;
                duty = status.duty_pct;
                return;
            }

            running = false;
            if (ok && status && status.state === "done") {
                calibrationDone();
                close();
                return;
            }
            // Idle: cancelled elsewhere or the service was restarted.
            error = (status && status.error) || message || i18n("The service stopped it.");
        });
    }

    Timer {
        interval: calibrationDialog.pollMs
        running: calibrationDialog.running
        repeat: true
        onTriggered: calibrationDialog.poll()
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: Kirigami.Units.largeSpacing

        PlasmaComponents.Label {
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            visible: !running
            text: i18n("Measures how fast the fans turn at which duty; the Fan tab then shows the speed beside the duty.\nIt takes up to a minute and gets loud. After it, or when you close this, your fan settings apply again.")
        }

        PlasmaComponents.Label {
            objectName: "calibrationError"
            Layout.fillWidth: true
            wrapMode: Text.WordWrap
            visible: error !== ""
            text: i18n("Not measured: %1", error)
            color: Kirigami.Theme.negativeTextColor
        }

        ColumnLayout {
            Layout.fillWidth: true
            visible: running
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Label {
                text: duty > 0 ? i18n("Testing %1% duty...", duty) : i18n("Starting calibration...")
            }

            QQC2.ProgressBar {
                Layout.fillWidth: true
                visible: !KanteStyle.active
                from: 0
                to: 100
                value: progress
            }

            KanteProgressBar {
                Layout.fillWidth: true
                visible: KanteStyle.active
                value: progress / 100
            }
        }

        RowLayout {
            Layout.fillWidth: true
            spacing: Kirigami.Units.smallSpacing

            Item { Layout.fillWidth: true }

            KantePlasmaButton {
                objectName: "calibrationCancel"
                text: i18n("Cancel")
                onClicked: calibrationDialog.close()
            }

            KantePlasmaButton {
                objectName: "calibrationStart"
                text: i18n("Start Calibration")
                visible: !running
                highlighted: true
                onClicked: calibrationDialog.start()
            }
        }
    }
}
