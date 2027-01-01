import QtQuick
import QtTest

import "../../package/contents/ui" as UI
import "MockBus.js" as MockBus

// ServiceConfig.qml against the mock backend: which answers reach the pages.
TestCase {
    id: test
    name: "ServiceConfig"

    property bool mockRunning: false
    property var duties: [] // every duty handed to the pages, in order
    property var store: null

    Component {
        id: storeComponent
        UI.ServiceConfig {
            onValuesChanged: test.duties.push(values.fan.manual.duty_pct)
        }
    }

    function i18n(text) { return text; }

    function initTestCase() {
        var answered = false;
        MockBus.call("Requests", function(ok) { mockRunning = ok; answered = true; });
        tryVerify(function() { return answered; }, 3000);
    }

    function init() {
        if (!mockRunning) { skip("mock backend not running; run via tests/run_unit_tests.sh"); }
        await_(function(done) { MockBus.call("Reset", done); });

        store = createTemporaryObject(storeComponent, test);
        await_(function(done) { store.save(duty(50), done); });
        tryVerify(function() { return duties.length > 0; }, 2000);
        duties = [];
    }

    // Runs call(done) and waits until it calls done().
    function await_(call) {
        var finished = false;
        call(function() { finished = true; });
        tryVerify(function() { return finished; }, 2000);
    }

    function duty(pct) { return { fan: { mode: "manual", manual: { duty_pct: pct } } }; }

    // Asked before the change, answered after it was sent: the old settings.
    function test_answerOlderThanAChange_isDropped() {
        store.json = "";
        store.load();
        store.save(duty(60));

        tryVerify(function() { return duties.indexOf(60) >= 0; }, 2000);
        compare(duties, [60]);
    }

    // The first change is answered while the second is on its way.
    function test_answerBetweenTwoChanges_isDropped() {
        await_(function(done) { MockBus.delaySaves(200, done); });
        store.save(duty(60));
        wait(100);
        store.save(duty(70));

        tryVerify(function() { return duties.indexOf(70) >= 0; }, 2000);
        compare(duties, [70]);
    }

    // A page kept its edit and skipped an answer: after the save it gets the
    // settings again, even if they are what it was sent last.
    function test_saveHandsOutSettings_evenUnchanged() {
        await_(function(done) { store.save(duty(50), done); });

        tryVerify(function() { return duties.length > 0; }, 2000);
        compare(duties, [50]);
    }
}
