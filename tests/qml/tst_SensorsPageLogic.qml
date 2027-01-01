import QtQuick
import QtTest

import "../../package/contents/ui" as UI
import "MockBus.js" as MockBus

// SensorsPage.qml calls the service (via Api.js) itself, so unlike the other
// *Logic tests this one needs the mock backend: tests/run_unit_tests.sh runs
// it on a private bus. Tests that need it skip() themselves if it's absent.
Item {
    id: root
    width: 432
    height: 700

    property bool mockRunning: false
    property var configData: null
    property var thermalData: null
    property bool expanded: false
    // The mock's sensors.
    readonly property string apu: "cpu@4c"
    readonly property string board: "local_f75303@4d"

    QtObject {
        id: plasmoid
        property QtObject configuration: QtObject {
            property var hiddenSensors: []
            property int historyMinutes: 5
        }
    }

    // Counts the writes: a reading must never cause one.
    SignalSpy { id: hiddenSpy; target: plasmoid.configuration; signalName: "hiddenSensorsChanged" }

    function i18n(text) {
        for (var i = 1; i < arguments.length; i++) {
            text = text.replace("%" + i, arguments[i]);
        }
        return text;
    }

    Component { id: sensorsPageComponent; UI.SensorsPage {} }

    TestCase {
        name: "SensorsPageLogic"
        when: windowShown
        property var sensorsPage: null

        function initTestCase() {
            var answered = false;
            MockBus.call("Requests", function(ok) { root.mockRunning = ok; answered = true; });
            tryVerify(function() { return answered; }, 3000);
        }

        function init() {
            root.configData = null;
            root.thermalData = null;
            plasmoid.configuration.hiddenSensors = [];
            plasmoid.configuration.historyMinutes = 5;
            if (root.mockRunning) {
                var done = false;
                MockBus.call("Reset", function() { done = true; });
                tryVerify(function() { return done; }, 2000);
            }
            sensorsPage = createTemporaryObject(sensorsPageComponent, root, { width: 432 });
        }

        // Calls of `member` in the mock backend's request log.
        function requests(member) {
            var list = null;
            MockBus.call("Requests", function(ok, text) {
                list = JSON.parse(text).filter(function(r) { return r.member === member; });
            });
            tryVerify(function() { return list !== null; }, 2000);
            return list;
        }

        function requestCount(member) {
            var count = -1;
            MockBus.call("Requests", function(ok, text) {
                count = JSON.parse(text).filter(function(r) { return r.member === member; }).length;
            });
            tryVerify(function() { return count >= 0; }, 2000);
            return count;
        }

        function test_seedTelemetryConfig_setsPollIntervalFromConfig() {
            root.configData = { telemetry: { poll_ms: 5000 } };
            compare(sensorsPage.telemetryPollMs, 5000);
        }

        function test_sensorList_derivedFromThermalData() {
            root.thermalData = { temps: { CPU: 50, GPU: 40, SSD: 35 } };
            compare(sensorsPage.availableSensors, ["CPU", "GPU", "SSD"]);
            // First population seeds the selection too, so the chart has something to show.
            compare(sensorsPage.selectedSensors, ["CPU", "GPU", "SSD"]);
        }

        // Samples of the test's own: the reply to the page's first fetch is dropped.
        function hold(samples) {
            sensorsPage.samplesGeneration++;
            sensorsPage.samples = samples;
        }

        function rows() {
            var found = [];
            (function walk(item) {
                if (item.objectName === "sensorRow") found.push(item);
                for (var i = 0; i < item.children.length; i++) walk(item.children[i]);
            })(sensorsPage);
            return found;
        }

        function twoSensors(apu, board) {
            root.thermalData = { temps: { "cpu@4c": apu, "local_f75303@4d": board } };
        }

        function test_rows_showNamesRangeAndCurrentValue() {
            hold([
                { ts_ms: 1000, temps: ({ "cpu@4c": 62, "local_f75303@4d": 61 }) },
                { ts_ms: 2000, temps: ({ "cpu@4c": 76, "local_f75303@4d": 63 }) }]);
            twoSensors(67, 62);

            var list = rows();
            compare(list.length, 2);
            compare(list[0].label, "CPU");
            compare(list[0].rawName, root.apu);
            compare(list[0].rangeText, "min 62 · max 76");
            compare(list[0].valueText, "67 °C");
            compare(list[1].label, "Mainboard");
        }

        function test_rows_areCheckboxesForKeyboardAndScreenReader() {
            twoSensors(50, 40);
            var row = rows()[0];
            var button = row.control;
            compare(button.Accessible.role, Accessible.CheckBox);
            verify(button.Accessible.name.indexOf("CPU") === 0, button.Accessible.name);
            verify(button.activeFocusOnTab);

            var keys = [Qt.Key_Space, Qt.Key_Return, Qt.Key_Enter];
            button.forceActiveFocus(Qt.TabFocusReason);
            for (var i = 0; i < keys.length; i++) {
                var before = row.shown;
                keyClick(keys[i]);
                compare(row.shown, !before, "key " + i);
                compare(button.Accessible.checked, row.shown);
            }
        }

        function test_click_hidesTheLineAndKeepsTheValues() {
            hold([
                { ts_ms: 1000, temps: ({ "cpu@4c": 50, "local_f75303@4d": 40 }) },
                { ts_ms: 2000, temps: ({ "cpu@4c": 55, "local_f75303@4d": 41 }) }]);
            twoSensors(55, 41);
            var row = rows()[0];
            waitForRendering(sensorsPage); // the rows have their places

            mouseClick(row);
            compare(row.shown, false);
            compare(Object.keys(sensorsPage.series), [root.board]);
            compare(row.rangeText, "min 50 · max 55");
            compare(plasmoid.configuration.hiddenSensors, [root.apu]);
            twoSensors(56, 42);
            compare(sensorsPage.selectedSensors, [root.board], "the choice survives polling");
            compare(rows()[0], row, "the same row keeps the keyboard focus");

            mouseClick(row);
            compare(plasmoid.configuration.hiddenSensors, []);
        }

        function test_choiceAndWindow_surviveARestart() {
            plasmoid.configuration.hiddenSensors = [root.apu];
            plasmoid.configuration.historyMinutes = 30;
            var page = createTemporaryObject(sensorsPageComponent, root);
            compare(page.windowSeconds, 1800);

            root.thermalData = { temps: { "cpu@4c": 50, "local_f75303@4d": 40, "gpu@4d": 45 } };
            compare(page.selectedSensors, [root.board, "gpu@4d"], "a new sensor shows");
        }

        function test_readings_writeNoConfiguration() {
            hiddenSpy.clear();
            twoSensors(50, 40);
            twoSensors(51, 41);
            hold([{ ts_ms: 1000, temps: ({ "cpu@4c": 50 }) }]);
            compare(hiddenSpy.count, 0);
        }

        function test_windowButtons_pickAndRemember() {
            var choice = findChild(sensorsPage, "historyWindow");
            compare(choice.minutes, 5);

            choice.picked(1);
            compare(sensorsPage.windowSeconds, 60);
            compare(plasmoid.configuration.historyMinutes, 1);
            compare(choice.minutes, 1);
        }

        function test_timeAxis_startsAtTheOldestSampleUntilTheWindowIsCovered() {
            var axis = findChild(sensorsPage, "timeAxis");
            var now = Date.now();
            hold([
                { ts_ms: now - 40000, temps: ({}) }, { ts_ms: now - 30000, temps: ({}) }, { ts_ms: now, temps: ({}) }]);
            compare(texts(axis, []), ["−40 s", "−20 s", "now"]);

            hold([
                { ts_ms: now - 298000, temps: ({}) }, { ts_ms: now - 296000, temps: ({}) }, { ts_ms: now, temps: ({}) }]);
            compare(texts(axis, []), ["−5 min", "−2:30 min", "now"]);
        }

        function test_rpmStrip_onlyWithFanReadings() {
            var strip = findChild(sensorsPage, "rpmChart");
            hold([{ ts_ms: 1000, temps: ({}), rpms: [] }]);
            verify(!strip.visible);

            hold([
                { ts_ms: 1000, temps: ({}), rpms: [2000] }, { ts_ms: 2000, temps: ({}), rpms: [3100] }]);
            verify(strip.visible);
            compare(strip.names, ["0"]);
            verify(strip.filled);
            compare(strip.minValue, 0);
            compare(strip.maxValue, 4000);
            compare(legends(sensorsPage, []).length, 0, "one fan needs no legend");
        }

        function test_charts_shareTheTimeAxis() {
            hold([
                { ts_ms: 1000, temps: ({ "cpu@4c": 50 }), rpms: [] },
                { ts_ms: 5000, temps: ({ "cpu@4c": 52 }), rpms: [2000] },
                { ts_ms: 9000, temps: ({ "cpu@4c": 54 }), rpms: [2100] }]);
            var names = ["tempChart", "rpmChart"];
            for (var i = 0; i < names.length; i++) {
                var range = findChild(sensorsPage, names[i]).timeRange;
                compare(range.from, 1000, names[i]);
                compare(range.to, 9000, names[i]);
            }
        }

        // The history may answer before the live readings, or instead of them.
        function test_historyAlone_drawsItsSensors() {
            hold([{ ts_ms: 1000, temps: ({ "cpu@4c": 50 }) }, { ts_ms: 2000, temps: ({ "cpu@4c": 52 }) }]);
            compare(sensorsPage.availableSensors, [root.apu]);
            compare(rows().length, 1);
        }

        function test_goneSensor_isOffTheAxisToo() {
            hold([{ ts_ms: 1000, temps: ({ "cpu@4c": 50, "gpu@4d": 99 }) }, { ts_ms: 2000, temps: ({ "cpu@4c": 52 }) }]);
            root.thermalData = { temps: { "cpu@4c": 52 } };
            compare(Object.keys(sensorsPage.series), [root.apu]);
        }

        function legends(item, found) {
            if (item.objectName === "fanLegend") found.push(item);
            for (var i = 0; i < item.children.length; i++) legends(item.children[i], found);
            return found;
        }

        function test_rpmStrip_oneLinePerFanWithLegend() {
            root.thermalData = { temps: ({}), fans: [{ name: "Left Fan", rpm: 2000 }, { name: "Right Fan", rpm: 2100 }] };
            hold([{ ts_ms: 1000, temps: ({}), rpms: [2000, 2100] }]);
            var strip = findChild(sensorsPage, "rpmChart");

            compare(strip.names, ["0", "1"]);
            verify(!strip.filled);
            verify(strip.colors[0] !== strip.colors[1]);
            var shown = texts(sensorsPage, []);
            verify(shown.indexOf("Left Fan") >= 0 && shown.indexOf("Right Fan") >= 0, JSON.stringify(shown));
        }

        function test_fetchHistory_populatesSeriesFromMockBackend() {
            if (!root.mockRunning) skip("mock backend not running; run via tests/run_unit_tests.sh");
            sensorsPage.windowSeconds = 3600;
            sensorsPage.fetchHistory();
            tryVerify(function() { return Object.keys(sensorsPage.series).length > 0; }, 2000);
            verify(sensorsPage.series[root.apu].length > 0);
        }

        function test_windowButtons_debounceIntoOneFetch() {
            if (!root.mockRunning) skip("mock backend not running; run via tests/run_unit_tests.sh");
            wait(50); // let the Component.onCompleted fetch land before we start counting
            var before = requestCount("ThermalHistorySince");

            sensorsPage.windowSeconds = 60; sensorsPage.scheduleFetch();
            sensorsPage.windowSeconds = 120; sensorsPage.scheduleFetch();
            sensorsPage.windowSeconds = 300; sensorsPage.scheduleFetch();

            wait(500);
            var after = requestCount("ThermalHistorySince");
            compare(after - before, 1, "three rapid clicks must coalesce into a single history fetch");
        }

        // The pages share one StackLayout; another tab hides this one, and
        // its chart needs no data then.
        function test_hiddenPage_fetchesNoHistory() {
            if (!root.mockRunning) skip("mock backend not running; run via tests/run_unit_tests.sh");
            root.configData = { telemetry: { poll_ms: 1000 } };
            sensorsPage.visible = false;
            root.expanded = true;
            wait(50);
            var before = requestCount("ThermalHistorySince");

            wait(2500);
            compare(requestCount("ThermalHistorySince") - before, 0, "no fetch while another tab shows");

            sensorsPage.visible = true;
            tryVerify(function() { return requestCount("ThermalHistorySince") - before === 1; }, 500,
                      "showing the tab fetches at once");
            root.expanded = false;
        }

        // The page keeps its samples and asks only for newer ones: the whole
        // history is ~170 KB at 30 min, parsed in plasmashell every 2 s.
        function test_fetchHistory_asksOnlyForNewSamples() {
            if (!root.mockRunning) skip("mock backend not running; run via tests/run_unit_tests.sh");
            sensorsPage.windowSeconds = 3600;
            sensorsPage.fetchHistory();
            tryVerify(function() { return sensorsPage.series[root.apu] && sensorsPage.series[root.apu].length >= 3; }, 2000);
            wait(50); // the mock's newest sample is "now"; let fetches in flight land
            var cpu = sensorsPage.series[root.apu];
            var newest = sensorsPage.samples[sensorsPage.samples.length - 1].ts_ms;
            sensorsPage.fetchHistory();
            tryVerify(function() { return sensorsPage.series[root.apu].length > cpu.length; }, 2000);

            var asked = requests("ThermalHistorySince");
            compare(asked[asked.length - 1].args[0], newest, "asks from the newest sample on");
            var times = sensorsPage.series[root.apu].map(function(p) { return p[0]; });
            for (var i = 1; i < times.length; i++) {
                verify(times[i] > times[i - 1], "no sample twice");
            }
        }

        function test_firstFetch_asksOnlyForTheWindow() {
            if (!root.mockRunning) skip("mock backend not running; run via tests/run_unit_tests.sh");
            wait(50);
            var asked = requests("ThermalHistorySince");
            var since = asked[asked.length - 1].args[0];
            verify(Math.abs(since - (Date.now() - sensorsPage.windowSeconds * 1000)) < 2000,
                   "the service keeps 30 min, the chart shows " + sensorsPage.windowSeconds + " s");
        }

        function test_widerWindow_fetchesAgainFromItsStart() {
            if (!root.mockRunning) skip("mock backend not running; run via tests/run_unit_tests.sh");
            sensorsPage.windowSeconds = 5;
            sensorsPage.scheduleFetch();
            tryVerify(function() { return sensorsPage.series[root.apu] && sensorsPage.series[root.apu].length === 1; }, 5000,
                      "5 s window: only the newest sample");

            sensorsPage.windowSeconds = 3600;
            sensorsPage.scheduleFetch();
            tryVerify(function() { return sensorsPage.series[root.apu] && sensorsPage.series[root.apu].length === 3; }, 5000,
                      "the older samples come back");
        }

        // Every text on the page that is shown.
        function texts(item, found) {
            if (!item.visible) return found;
            if (typeof item.text === "string") found.push(item.text);
            for (var i = 0; i < item.children.length; i++) texts(item.children[i], found);
            return found;
        }

        // Deselecting all selected all again with the next poll.
        function test_allDeselected_staysDeselected() {
            root.thermalData = { temps: { "cpu@4c": 55 } };
            compare(sensorsPage.selectedSensors, ["cpu@4c"], "all at first");
            hold([{ ts_ms: Date.now(), temps: ({ "cpu@4c": 55 }) }]);

            rows()[0].clicked();
            root.thermalData = { temps: { "cpu@4c": 56 } };

            compare(sensorsPage.selectedSensors, []);
            compare(Object.keys(sensorsPage.series), [], "no lines");
            var shown = texts(sensorsPage, []);
            verify(shown.indexOf("No sensor selected") >= 0, JSON.stringify(shown));
            verify(shown.indexOf("Waiting for sensor data…") < 0);
        }

        // Runs `fetch` and waits until its history request was answered.
        function fetchAndSettle(fetch) {
            var before = requestCount("ThermalHistorySince");
            fetch();
            tryVerify(function() { return requestCount("ThermalHistorySince") > before; }, 2000);
            wait(100);
        }

        // A clock set back (dual boot with the RTC in local time, then NTP)
        // leaves samples in the future. The chart must follow the new readings,
        // not wait an hour for the clock to pass the old ones.
        function test_clockSetBack_dropsHeldFutureSamples() {
            if (!root.mockRunning) skip("mock backend not running; run via tests/run_unit_tests.sh");
            sensorsPage.windowSeconds = 3600;
            fetchAndSettle(sensorsPage.scheduleFetch);
            sensorsPage.samples = [{ ts_ms: Date.now() + 3600000, temps: ({ "cpu@4c": 99 }) }];

            fetchAndSettle(sensorsPage.fetchHistory);
            compare(sensorsPage.series[root.apu].map(function(p) { return p[1]; }), [50, 55, 60],
                    "the current readings, not the one an hour ahead");
        }

        function test_clockSetBack_ignoresFutureSamplesFromTheService() {
            if (!root.mockRunning) skip("mock backend not running; run via tests/run_unit_tests.sh");
            var added = false;
            MockBus.call("AddFutureSample", function() { added = true; });
            tryVerify(function() { return added; }, 2000);
            sensorsPage.windowSeconds = 3600;
            fetchAndSettle(sensorsPage.scheduleFetch);

            compare(sensorsPage.series[root.apu].map(function(p) { return p[1]; }), [50, 55, 60],
                    "the current readings, not the one an hour ahead");
        }
    }
}
