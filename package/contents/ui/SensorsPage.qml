import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "Kante"

import "js/Api.js" as Api
import "js/ColorGrading.js" as ColorGrading
import "js/SensorNames.js" as SensorNames
import "js/SensorSeries.js" as SensorSeries
import "js/UiMemory.js" as UiMemory

// Top to bottom: temperature chart, fan speeds on the same time axis, the
// sensors as a list that also switches their lines, the time window.
ColumnLayout {
    id: sensorsPage
    spacing: Kirigami.Units.smallSpacing

    property var availableSensors: []
    property var fanNames: []
    // Raw names the user switched off; kept across restarts. New sensors show.
    property var hiddenSensors: UiMemory.list(plasmoid.configuration.hiddenSensors)
    readonly property var selectedSensors: availableSensors.filter(function(name) { return hiddenSensors.indexOf(name) < 0; })
    readonly property bool noneSelected: availableSensors.length > 0 && selectedSensors.length === 0
    readonly property var sensorLabels: SensorNames.labels(availableSensors, translate)
    // The window's samples as the service sent them, oldest first. A fetch
    // asks only for newer ones: the whole history is ~170 KB at 30 min.
    property var samples: []
    // Bumped when `samples` starts over; a reply for an older one is dropped.
    property int samplesGeneration: 0
    // A sample further ahead than this is from before the clock was set back
    // (dual boot with the RTC in local time, then NTP).
    readonly property int clockSlackMs: 5000
    property int windowSeconds: UiMemory.minutes(plasmoid.configuration.historyMinutes) * 60
    property int telemetryPollMs: 0 // the service's; 0 until it answers

    readonly property var series: SensorSeries.tempSeries(samples, selectedSensors)
    readonly property var speeds: SensorSeries.rpmSeries(samples)
    readonly property var sampleTimes: samples.map(function(s) { return s.ts_ms; })
    readonly property var fanKeys: Object.keys(speeds)
    readonly property var timeSpan: SensorSeries.timeSpan(samples, windowSeconds * 1000)

    // Relative luminance of the theme background, used to tune sensor line
    // colors for contrast (see ColorGrading.sensorColor) instead of relying
    // on one fixed hex palette that only reads well in one color scheme.
    readonly property bool darkTheme: ColorGrading.isDark(Kirigami.Theme.backgroundColor)

    // Text for screen readers: the drawn lines carry no information for them.
    readonly property string chartSummary: {
        var keys = Object.keys(series);
        if (noneSelected) {
            return i18n("No sensor selected");
        }
        if (keys.length === 0) {
            return i18n("Sensor temperature chart, no data yet");
        }
        var parts = [];
        for (var i = 0; i < keys.length; i++) {
            var pts = series[keys[i]];
            parts.push((sensorLabels[keys[i]] || keys[i]) + ": " + pts[pts.length - 1][1].toFixed(1) + "°C");
        }
        return i18n("Sensor temperature chart. Latest: %1", parts.join(", "));
    }

    function translate(text, arg) { return arg === undefined ? i18n(text) : i18n(text, arg); }

    function sensorColor(name) {
        return ColorGrading.sensorColor(name, availableSensors, darkTheme, KanteStyle.active ? KanteStyle.dataColor : null);
    }

    function fanColor(index) {
        return ColorGrading.fanColor(index, darkTheme, KanteStyle.active ? KanteStyle.dataColor : null);
    }

    function fanLabel(key) { return fanNames[key] || i18n("Fan %1", Number(key) + 1); }

    Component.onCompleted: {
        seedTelemetryConfig(root.configData);
        seedSensors(root.thermalData);
        fetchHistory();
    }

    // Until the first live reading the history says which sensors there are.
    onSamplesChanged: {
        if (availableSensors.length === 0 && samples.length > 0) {
            availableSensors = Object.keys(samples[samples.length - 1].temps || {});
        }
    }

    // Back on this tab: the chart missed the fetches while hidden.
    onVisibleChanged: if (visible && root.expanded) fetchHistory()

    Connections {
        target: root
        function onConfigDataChanged() { seedTelemetryConfig(root.configData); }
        function onExpandedChanged() { if (root.expanded && sensorsPage.visible) fetchHistory(); }
        function onThermalDataChanged() { seedSensors(root.thermalData); }
    }

    Timer {
        id: historyTimer
        interval: Math.max(1000, telemetryPollMs)
        // SensorsPage lives inside the popup's StackLayout, which Plasma may
        // keep instantiated in the background after the popup is closed for
        // faster reopening - without this it would keep polling
        // ThermalHistory forever, well past whatever's actually
        // visible.
        // Another tab hides the page: it fetches when shown again.
        running: root.expanded && sensorsPage.visible
        repeat: true
        onTriggered: fetchHistory()
    }

    // Debounces quick clicks through the window buttons.
    Timer {
        id: fetchDebounce
        interval: 250
        // A wider window needs older samples: start over from its beginning.
        onTriggered: {
            samples = [];
            samplesGeneration++;
            fetchHistory();
        }
    }
    function scheduleFetch() { fetchDebounce.restart(); }

    // Sensors and fans of the shared thermal poll. Assigned only on a change:
    // a new list rebuilds the rows and drops their keyboard focus.
    function seedSensors(data) {
        if (!data || !data.temps) {
            return;
        }
        var sensors = Object.keys(data.temps);
        if (JSON.stringify(sensors) !== JSON.stringify(availableSensors)) {
            availableSensors = sensors;
        }
        fanNames = (data.fans || []).map(function(fan) { return fan.name; });
    }

    function seedTelemetryConfig(data) {
        if (!data || !data.telemetry) return;
        telemetryPollMs = data.telemetry.poll_ms;
        historyTimer.interval = Math.max(1000, telemetryPollMs);
    }

    function fetchHistory() {
        // Asking from a sample in the future would get nothing until the
        // clock passes it: start over from the window.
        if (samples.length > 0 && samples[samples.length - 1].ts_ms > Date.now() + clockSlackMs) {
            samples = [];
            samplesGeneration++;
        }
        var generation = samplesGeneration;
        var since = samples.length > 0
            ? samples[samples.length - 1].ts_ms
            : Date.now() - windowSeconds * 1000;

        Api.thermalHistorySince(since, function(ok, data) {
            if (!ok || !data || generation !== samplesGeneration) return;

            // Drop what left the window, append what is new (two fetches
            // in flight may both bring the same sample) and not ahead of
            // the clock.
            var cutoff = Date.now() - windowSeconds * 1000;
            var ahead = Date.now() + clockSlackMs;
            var kept = samples.filter(function(s) { return s.ts_ms >= cutoff; });
            var newest = kept.length > 0 ? kept[kept.length - 1].ts_ms : -Infinity;
            for (var i = 0; i < data.length; i++) {
                if (data[i].ts_ms <= newest || data[i].ts_ms < cutoff || data[i].ts_ms > ahead) continue;
                kept.push(data[i]);
                newest = data[i].ts_ms;
            }
            samples = kept;
        });
    }

    // Only a click writes the configuration, never a reading.
    function toggleSensor(name) {
        hiddenSensors = UiMemory.toggle(hiddenSensors, name);
        plasmoid.configuration.hiddenSensors = hiddenSensors;
    }

    function pickWindow(minutes) {
        plasmoid.configuration.historyMinutes = minutes;
        windowSeconds = minutes * 60;
        scheduleFetch();
    }

    // --- Temperatures ---
    Item {
        Layout.fillWidth: true
        Layout.preferredHeight: Kirigami.Units.gridUnit * 7
        Layout.minimumHeight: Kirigami.Units.gridUnit * 6
        z: 1

        HistoryChart {
            id: tempChart
            objectName: "tempChart"
            anchors.fill: parent
            // Kante scales its quarter lines itself; the Canvas takes nice steps.
            readonly property var axis: KanteStyle.active
                ? SensorSeries.scale(aligned.values) : SensorSeries.ticks(sensorsPage.series)
            series: sensorsPage.series
            times: sensorsPage.sampleTimes
            names: sensorsPage.availableSensors
            colors: sensorsPage.availableSensors.map(sensorsPage.sensorColor)
            labels: sensorsPage.sensorLabels
            minValue: axis.min
            maxValue: axis.max
            step: axis.step || 1
            unit: " °C"
            summary: sensorsPage.chartSummary
        }

        // Empty state
        ColumnLayout {
            anchors.centerIn: parent
            visible: Object.keys(sensorsPage.series).length === 0
            spacing: Kirigami.Units.smallSpacing

            Kirigami.Icon {
                Layout.alignment: Qt.AlignHCenter
                source: "office-chart-line"
                width: Kirigami.Units.iconSizes.medium
                height: width
                opacity: 0.4
            }
            PlasmaComponents.Label {
                Layout.alignment: Qt.AlignHCenter
                text: sensorsPage.noneSelected ? i18n("No sensor selected") : i18n("Waiting for sensor data…")
                opacity: 0.5
            }
        }
    }

    // --- Fan speeds ---
    ColumnLayout {
        Layout.fillWidth: true
        visible: sensorsPage.fanKeys.length > 0
        spacing: 0

        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: Kirigami.Units.smallSpacing
            spacing: Kirigami.Units.largeSpacing

            PlasmaComponents.Label {
                text: i18n("Fan speed (RPM)")
                font.pointSize: Kirigami.Theme.smallFont.pointSize
                opacity: 0.7
            }

            // Legend, needed only to tell several fans apart.
            Repeater {
                model: sensorsPage.fanKeys.length > 1 ? sensorsPage.fanKeys : []
                Row {
                    objectName: "fanLegend"
                    required property string modelData
                    spacing: Kirigami.Units.smallSpacing / 2

                    KanteChip {
                        visible: KanteStyle.active
                        interactive: false
                        text: sensorsPage.fanLabel(parent.modelData)
                        chipColor: sensorsPage.fanColor(Number(parent.modelData))
                    }
                    Rectangle {
                        visible: !KanteStyle.active
                        width: Kirigami.Units.gridUnit / 2
                        height: width
                        anchors.verticalCenter: parent.verticalCenter
                        radius: width / 2
                        color: sensorsPage.fanColor(Number(parent.modelData))
                        Accessible.ignored: true // decorative; the label names the fan
                    }
                    PlasmaComponents.Label {
                        visible: !KanteStyle.active
                        text: sensorsPage.fanLabel(parent.modelData)
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                    }
                }
            }
        }

        HistoryChart {
            objectName: "rpmChart"
            Layout.fillWidth: true
            // KanteLineChart labels every quarter: it needs the height for five.
            Layout.preferredHeight: Kirigami.Units.gridUnit * (KanteStyle.active ? 5 : 3)
            z: 1
            series: sensorsPage.speeds
            times: sensorsPage.sampleTimes
            names: sensorsPage.fanKeys
            colors: sensorsPage.fanKeys.map(function(key) { return sensorsPage.fanColor(Number(key)); })
            labels: {
                var out = {};
                sensorsPage.fanKeys.forEach(function(key) { out[key] = sensorsPage.fanLabel(key); });
                return out;
            }
            maxValue: SensorSeries.rpmTop(sensorsPage.speeds)
            step: maxValue
            filled: sensorsPage.fanKeys.length === 1
            summary: i18n("Fan speed chart")
        }
    }

    // --- Time axis, under the lines of both charts ---
    Item {
        objectName: "timeAxis"
        Layout.fillWidth: true
        Layout.preferredHeight: oldest.implicitHeight
        visible: sensorsPage.timeSpan !== null

        readonly property real ms: sensorsPage.timeSpan ? sensorsPage.timeSpan.ms : 0

        PlasmaComponents.Label {
            id: oldest
            x: tempChart.plotLeft
            text: SensorSeries.agoText(parent.ms, sensorsPage.translate)
            font.pointSize: Kirigami.Theme.smallFont.pointSize
        }
        PlasmaComponents.Label {
            x: tempChart.plotLeft + (parent.width - tempChart.plotLeft - tempChart.plotRight - width) / 2
            text: SensorSeries.agoText(parent.ms / 2, sensorsPage.translate)
            font.pointSize: Kirigami.Theme.smallFont.pointSize
        }
        PlasmaComponents.Label {
            x: parent.width - tempChart.plotRight - width
            text: SensorSeries.agoText(0, sensorsPage.translate)
            font.pointSize: Kirigami.Theme.smallFont.pointSize
        }
    }

    // --- Sensors ---
    ColumnLayout {
        Layout.fillWidth: true
        spacing: 0

        Repeater {
            model: sensorsPage.availableSensors
            SensorRow {
                required property string modelData
                objectName: "sensorRow"
                Layout.fillWidth: true
                rawName: modelData
                label: sensorsPage.sensorLabels[modelData] || modelData
                dotColor: sensorsPage.sensorColor(modelData)
                stats: SensorSeries.stats(sensorsPage.samples, modelData)
                current: root.thermalData && root.thermalData.temps ? root.thermalData.temps[modelData] : undefined
                shown: sensorsPage.hiddenSensors.indexOf(modelData) < 0
                onClicked: sensorsPage.toggleSensor(modelData)
            }
        }
    }

    HistoryWindow {
        objectName: "historyWindow"
        Layout.fillWidth: true
        Layout.margins: Kirigami.Units.smallSpacing
        minutes: Math.round(sensorsPage.windowSeconds / 60)
        onPicked: function(minutes) { sensorsPage.pickWindow(minutes); }
    }
}
