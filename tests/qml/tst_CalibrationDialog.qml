import QtQuick
import QtTest

import "../../package/contents/ui" as UI
import "MockBus.js" as Mock

// The dialog against the mock service: the service must be told to stop in
// every way the dialog can go away.
Item {
    id: root
    width: 500
    height: 400

    property bool expanded: true
    readonly property var plasmoid: ({ configuration: {} })
    function i18n(text) {
        for (var i = 1; i < arguments.length; i++) {
            text = text.replace("%" + i, arguments[i]);
        }
        return text;
    }

    Component { id: dialogComponent; UI.CalibrationDialog {} }
    SignalSpy { id: doneSpy; signalName: "calibrationDone" }

    TestCase {
        name: "CalibrationDialog"
        when: windowShown
        property var dialog: null

        function init() {
            root.expanded = true;
            var ready = false;
            Mock.call("Reset", function() { ready = true; });
            tryVerify(function() { return ready; });
            dialog = createTemporaryObject(dialogComponent, root);
            doneSpy.target = dialog;
            doneSpy.clear();
        }

        // How often the mock got `method` since init().
        function calls(method) {
            var log = null;
            Mock.call("Requests", function(ok, text) { log = JSON.parse(text); });
            tryVerify(function() { return log !== null; });
            return log.filter(function(r) { return r.member === method; }).length;
        }

        function begin() {
            dialog.open();
            tryVerify(function() { return dialog.opened; });
            dialog.start();
            tryVerify(function() { return dialog.running; });
        }

        function test_measuresAndCloses() {
            begin();
            doneSpy.wait(5000);
            tryVerify(function() { return !dialog.visible; });
            verify(!dialog.running);
            compare(calls("CancelCalibration"), 0);
        }

        function test_cancelButton() {
            begin();
            findChild(dialog.contentItem, "calibrationCancel").clicked();
            tryVerify(function() { return calls("CancelCalibration") === 1; });
            verify(!dialog.running);
        }

        function test_closedPopup() {
            begin();
            root.expanded = false;
            tryVerify(function() { return calls("CancelCalibration") === 1; });
            tryVerify(function() { return !dialog.visible; });
        }

        function test_removedWidget() {
            begin();
            dialog.destroy();
            tryVerify(function() { return calls("CancelCalibration") === 1; });
        }

        function test_failureIsShown() {
            Mock.failCalibration("the laptop is too hot", function() {});
            begin();
            tryVerify(function() { return !dialog.running; });
            compare(dialog.error, "the laptop is too hot");
            verify(dialog.visible);
            compare(doneSpy.count, 0);
        }
    }
}
