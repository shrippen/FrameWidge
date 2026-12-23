import QtQuick
import QtTest

import "../../package/contents/ui" as UI
import "MockBus.js" as MockBus

// The System Info settings page against the mock backend.
Item {
    id: root
    width: 600
    height: 500

    property bool mockRunning: false

    function i18n(text) { return text; }

    Component { id: pageComponent; UI.ConfigSystemInfo { width: 600; height: 500 } }

    TestCase {
        name: "ConfigSystemInfo"

        function initTestCase() {
            var answered = false;
            MockBus.call("Reset", function(ok) { root.mockRunning = ok; answered = true; });
            tryVerify(function() { return answered; }, 3000);
        }

        function test_pollInterval_waitsForTheService() {
            if (!root.mockRunning) skip("mock backend not running; run via tests/run_unit_tests.sh");
            var page = createTemporaryObject(pageComponent, root);
            var field = findChild(page, "telemetryPollField");
            compare(field.enabled, false, "500 is no value of the service");
            tryCompare(field, "enabled", true, 2000);
            compare(field.value, 2000);
        }

        function test_refusedPollIntervalFallsBack() {
            if (!root.mockRunning) skip("mock backend not running; run via tests/run_unit_tests.sh");
            var page = createTemporaryObject(pageComponent, root);
            tryVerify(function() { return page.serviceConfig.values !== null; }, 2000);

            var rejecting = false;
            MockBus.rejectSaves("not authorized", function() { rejecting = true; });
            tryVerify(function() { return rejecting; }, 2000);

            page.setTelemetryPoll(5000);
            tryCompare(page.serviceConfig, "saveError", "not authorized", 2000);
            tryCompare(page, "telemetryPollMs", 2000, 2000);
        }
    }
}
