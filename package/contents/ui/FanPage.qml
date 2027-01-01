import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami

import "Kante"
import "KantePlasma"
import "js/Api.js" as Api
import "js/ColorGrading.js" as ColorGrading
import "js/CurveMath.js" as CurveMath
import "js/HeatHint.js" as HeatHint
import "js/PerFan.js" as PerFan
import "js/Presets.js" as Presets
import "js/Readings.js" as Readings
import "js/SensorNames.js" as SensorNames

ColumnLayout {
    id: fanPage
    spacing: Kirigami.Units.smallSpacing

    // Settings as the service sends them. Until its first answer the page is
    // locked; what stands here is no default, only harmless (full duty, no stop).
    property string fanMode: "disabled" // disabled = Auto, manual, curve
    property int manualDutyPct: 100
    property int hysteresisC: 0
    property int rateLimitPctPerStep: 100
    property int rateLimitDownPctPerStep: 100
    property bool rateLimitDownEnabled: false
    property int pollMs: 0
    property var curvePoints: []
    property var selectedSensors: []

    // Width from which the curve settings fit two label | spin box pairs per row.
    readonly property real wideControlsWidth: Kirigami.Units.gridUnit * 32

    // Per-fan overrides
    property var overrides: []
    property int activeFan: PerFan.ALL // whose settings the page shows
    // Settings below can be changed: those for all fans, or the fan has its own.
    readonly property bool editable: configLoaded && (activeFan === PerFan.ALL || !!PerFan.own(overrides, activeFan)[PerFan.keyOf(fanMode)])

    // Speeds measured by the service per duty, null before.
    property var calibration: null

    // Live data
    property int liveRpm: activeFan !== PerFan.ALL && activeFan < fanCount ? root.thermalData.fans[activeFan].rpm : root.fanRpm
    property real liveTemp: root.cpuTemp

    // Relative luminance of the theme background, used to tune each
    // marker's color the same way SensorsPage tunes its chart lines.
    readonly property bool darkTheme: ColorGrading.isDark(Kirigami.Theme.backgroundColor)

    // One live marker per sensor feeding this curve, colored to match that
    // sensor's line in the Sensors tab.
    readonly property var curveLiveMarkers: {
        var temps = root.thermalData && root.thermalData.temps ? root.thermalData.temps : {};
        var kanteColor = KanteStyle.active ? KanteStyle.dataColor : null;
        var labels = SensorNames.labels(availableSensors, function(text) { return i18n(text); });
        return Readings.curveSensors(temps, selectedSensors).map(function(name) {
            var color = ColorGrading.sensorColor(name, availableSensors, darkTheme, kanteColor);
            return { label: labels[name], temp: temps[name], color: color };
        });
    }

    // Sensors / fan topology come from the shared thermal poll, not a private fetch
    readonly property var availableSensors: root.thermalData && root.thermalData.temps ? Object.keys(root.thermalData.temps) : []
    readonly property int fanCount: root.thermalData && root.thermalData.fans ? root.thermalData.fans.length : 0
    readonly property var fanNames: {
        if (!root.thermalData || !root.thermalData.fans) return [];
        var names = [];
        for (var i = 0; i < root.thermalData.fans.length; i++) {
            names.push(root.thermalData.fans[i].name || i18n("Fan %1", i + 1));
        }
        return names;
    }

    property bool configLoaded: false
    property bool applyGuard: false // suppress re-apply while seeding from server state

    // --- Curve presets ---
    // Stored by the service in fan.presets: it applies a preset tagged with a
    // power source by itself when the laptop is plugged in or unplugged.
    // Activities are a session matter, so the widget switches those
    // (ActivityPresets.qml).
    property var presets: []
    property alias selectedPresetIndex: presetRow.selectedIndex

    function persistPresets(updated) {
        presets = updated;
        root.saveConfig({ fan: { presets: updated } });
    }

    function applyPreset(index) {
        if (index < 0 || index >= presets.length) return;
        var c = presets[index].curve || {};
        showFan(PerFan.ALL); // a preset is for all fans
        fanMode = "curve"; // a curve preset only means something under curve mode
        curvePoints = c.points || curvePoints;
        hysteresisC = c.hysteresis_c !== undefined ? c.hysteresis_c : hysteresisC;
        rateLimitPctPerStep = c.rate_limit_pct_per_step || rateLimitPctPerStep;
        rateLimitDownEnabled = c.rate_limit_down_pct_per_step !== undefined && c.rate_limit_down_pct_per_step !== null;
        rateLimitDownPctPerStep = c.rate_limit_down_pct_per_step || rateLimitPctPerStep;
        pollMs = c.poll_ms || pollMs;
        selectedSensors = c.sensors || selectedSensors;
        applyMode();
    }

    // Presets of FrameWidge 1.2 and older lived in the widget's KConfig
    // (fanCurvePresetsJson). Moved into the service once.
    function migrateLocalPresets(servicePresets) {
        var merged = Presets.migrated(plasmoid.configuration.fanCurvePresetsJson, servicePresets);
        if (!merged) return;
        root.saveConfig({ fan: { presets: merged } }, function(ok) {
            if (ok) plasmoid.configuration.fanCurvePresetsJson = "";
        });
    }

    Connections {
        target: root.activityPresets
        function onSwitched(index) { presetRow.choose(index); }
    }

    Component.onCompleted: {
        if (root.configData) seedFromConfig(root.configData);
    }

    // Coalesces rapid slider drags into a single request instead of one POST per pixel
    Timer {
        id: applyDebounce
        interval: 350
        onTriggered: applyMode()
    }
    function scheduleApply() { applyDebounce.restart(); }

    Connections {
        target: root
        // A waiting edit stays; its save brings the settings again.
        function onConfigDataChanged() { if (!applyDebounce.running) seedFromConfig(root.configData); }
    }

    function seedFromConfig(data) {
        if (!data || !data.fan) return;
        applyGuard = true;
        var fan = data.fan;
        fanMode = fan.mode;
        overrides = fan.overrides || [];
        calibration = fan.calibration || null;
        showSettings(fan);
        presets = fan.presets || [];
        if (!configLoaded) migrateLocalPresets(presets);
        configLoaded = true;
        applyGuard = false;
    }

    // Puts the settings of the active fan on the page: its own, else those for all in `fan`.
    // Reads `overrides`, not `fan`: a change just sent is not in there yet.
    function showSettings(fan) {
        var own = PerFan.own(overrides, activeFan);
        var manual = own.manual || fan.manual;
        if (manual) manualDutyPct = manual.duty_pct;
        var c = own.curve || fan.curve;
        if (c) {
            curvePoints = c.points;
            hysteresisC = c.hysteresis_c;
            rateLimitPctPerStep = c.rate_limit_pct_per_step;
            rateLimitDownEnabled = c.rate_limit_down_pct_per_step !== undefined && c.rate_limit_down_pct_per_step !== null;
            rateLimitDownPctPerStep = c.rate_limit_down_pct_per_step || rateLimitPctPerStep;
            pollMs = c.poll_ms;
            selectedSensors = c.sensors || [];
        }
    }

    // The settings on the page for the current mode, null for Auto.
    function shownSetting() {
        if (fanMode === "manual") return { duty_pct: Math.max(0, Math.min(100, manualDutyPct)) };
        return fanMode === "curve" ? buildCurveConfig() : null;
    }

    // Shows the settings of `fan`; a change still waiting is saved for the fan it was made for.
    function showFan(fan) {
        if (fan === activeFan) return;
        if (applyDebounce.running) {
            applyDebounce.stop();
            applyMode();
        }
        activeFan = fan;
        if (root.configData && root.configData.fan) showSettings(root.configData.fan);
    }

    // On: the fan starts with what it runs on now. Off: it follows all fans again.
    function setOwn(own) {
        overrides = PerFan.withOwn(overrides, activeFan, PerFan.keyOf(fanMode), own ? shownSetting() : null);
        root.saveConfig({ fan: { overrides: overrides } });
    }

    function applyMode() {
        if (applyGuard) return;
        var patch = { fan: { mode: fanMode } };
        var key = PerFan.keyOf(fanMode);
        if (activeFan !== PerFan.ALL) {
            if (key !== "" && editable) overrides = PerFan.withOwn(overrides, activeFan, key, shownSetting());
        } else if (key !== "") {
            patch.fan[key] = shownSetting();
        }
        if (overrides.length > 0) {
            patch.fan.overrides = overrides;
        }
        root.saveConfig(patch);
    }

    function buildCurveConfig() {
        var cfg = {
            points: curvePoints,
            hysteresis_c: hysteresisC,
            rate_limit_pct_per_step: rateLimitPctPerStep,
            poll_ms: pollMs,
            sensors: selectedSensors
        };
        // null, not left out: the service merges patches, a missing key keeps the old rate.
        cfg.rate_limit_down_pct_per_step = rateLimitDownEnabled ? rateLimitDownPctPerStep : null;
        return cfg;
    }

    // Hidden on a single fan's tab: a preset is for all fans. Auto has no tabs.
    FanPresets {
        id: presetRow
        objectName: "fanPresets"
        Layout.fillWidth: true
        Layout.margins: Kirigami.Units.smallSpacing
        visible: activeFan === PerFan.ALL || fanMode === "disabled"
        enabled: configLoaded
        presets: fanPage.presets
        mode: activeFan === PerFan.ALL ? fanMode : "disabled"
        // On a fan's tab the page shows that fan's curve.
        curve: activeFan === PerFan.ALL || !root.configData ? buildCurveConfig() : root.configData.fan.curve
        // Known to ActivityPresets.qml, which switches also while this page does not exist.
        activities: root.activityPresets.activities
        currentActivityId: root.activityPresets.currentActivityId
        onLoadRequested: function(index) { applyPreset(index); }
        onEdited: function(updated) { persistPresets(updated); }
    }

    Kirigami.Separator { Layout.fillWidth: true }

    // --- Live info ---
    RowLayout {
        Layout.fillWidth: true
        Layout.margins: Kirigami.Units.smallSpacing
        spacing: Kirigami.Units.largeSpacing

        PlasmaComponents.Label {
            text: {
                if (fanMode === "disabled") return i18n("Mode: Auto");
                if (fanMode === "manual") return i18n("Mode: Manual (%1%)", manualDutyPct);
                if (fanMode === "curve") return i18n("Mode: Curve");
                return "";
            }
            font.bold: true
            // Takes the free space and gives it up first: longer translations of the live
            // values on the right must not be pushed past the edge.
            Layout.fillWidth: true
            elide: Text.ElideRight
        }

        PlasmaComponents.Label {
            visible: liveTemp >= 0
            text: i18n("CPU: %1 °C", Math.round(liveTemp))
            opacity: 0.7
        }

        PlasmaComponents.Label {
            visible: liveRpm >= 0
            text: i18n("Fan: %1 RPM", liveRpm)
            opacity: 0.7
        }
    }

    // --- Loading state ---
    RowLayout {
        Layout.fillWidth: true
        Layout.margins: Kirigami.Units.smallSpacing
        visible: !configLoaded
        spacing: Kirigami.Units.smallSpacing

        PlasmaComponents.BusyIndicator {
            Layout.preferredWidth: Kirigami.Units.iconSizes.small
            Layout.preferredHeight: width
            running: !configLoaded
        }
        PlasmaComponents.Label {
            text: i18n("Loading fan configuration…")
            opacity: 0.6
        }
    }

    // --- Mode selector ---
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.smallSpacing
        enabled: configLoaded
        opacity: configLoaded ? 1 : 0.4
        Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }

        QQC2.RadioButton {
            KanteCheckSkin { control: parent; shape: KanteCheckSkin.Shape.Radio }
            text: i18n("Auto")
            checked: fanMode === "disabled"
            onClicked: { fanMode = "disabled"; applyMode(); }
        }
        QQC2.RadioButton {
            KanteCheckSkin { control: parent; shape: KanteCheckSkin.Shape.Radio }
            text: i18n("Manual")
            checked: fanMode === "manual"
            onClicked: { fanMode = "manual"; applyMode(); }
        }
        QQC2.RadioButton {
            KanteCheckSkin { control: parent; shape: KanteCheckSkin.Shape.Radio }
            text: i18n("Curve")
            checked: fanMode === "curve"
            onClicked: { fanMode = "curve"; applyMode(); }
        }
    }

    // With several fans; a single one only if it has own settings (from framework-control).
    FanTabs {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        visible: (fanCount > 1 || overrides.length > 0) && fanMode !== "disabled"
        enabled: configLoaded
        names: fanNames
        current: activeFan
        own: editable
        onPicked: function(fan) { showFan(fan); }
        onOwnToggled: function(own) { setOwn(own); }
    }

    // --- Manual duty ---
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        visible: fanMode === "manual"
        enabled: editable
        opacity: editable ? 1 : 0.4
        Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
        spacing: Kirigami.Units.smallSpacing

        PlasmaComponents.Label { text: i18n("Duty:") }

        QQC2.Slider {
            KanteSliderSkin { control: parent }
            Layout.fillWidth: true
            from: 0
            to: 100
            stepSize: 1
            value: manualDutyPct
            onMoved: {
                manualDutyPct = Math.round(value);
                scheduleApply();
            }
        }

        PlasmaComponents.Label {
            objectName: "dutyLabel"
            readonly property int rpm: PerFan.rpmAt(calibration, activeFan, manualDutyPct)
            text: rpm >= 0 ? i18n("%1% ≈ %2 RPM", manualDutyPct, rpm) : manualDutyPct + "%"
            Layout.minimumWidth: Kirigami.Units.gridUnit * 2.5
        }
    }

    PlasmaComponents.Label {
        objectName: "heatHint"
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        visible: text !== ""
        wrapMode: Text.WordWrap
        color: Kirigami.Theme.neutralTextColor
        text: {
            switch (HeatHint.kind(fanMode, manualDutyPct, root.thermalData)) {
            case HeatHint.GUARDING: return i18n("Too hot: the laptop controls the fans until it has cooled down.");
            case HeatHint.SLOW: return i18n("So slow the laptop can get hot. From 90 °C on it controls the fans itself.");
            case HeatHint.SLOW_UNGUARDED: return i18n("So slow the laptop can get hot.");
            default: return "";
            }
        }
    }

    CalibrationDialog {
        id: calibrationDialog
        onCalibrationDone: root.loadConfig()
    }

    // --- Curve controls ---
    ColumnLayout {
        Layout.fillWidth: true
        Layout.margins: Kirigami.Units.smallSpacing
        visible: fanMode === "curve"
        enabled: editable
        opacity: editable ? 1 : 0.4
        Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
        spacing: Kirigami.Units.smallSpacing

        // Kante styles: KanteCurveEditor; the live readings are its markers.
        KanteCurveEditor {
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 12
            visible: KanteStyle.active
            points: CurveMath.toKantePoints(fanPage.curvePoints)
            markers: fanPage.curveLiveMarkers.map(function(m) {
                return { x: m.temp, label: (m.label !== "" ? m.label + " " : "") + i18n("%1 °C", Math.round(m.temp)), color: m.color !== "" ? m.color : KanteStyle.tagColor };
            })
            xMax: 100
            yMax: 100
            xUnit: "°"
            yUnit: "%"
            // The backend takes any duty per point; do not force a rising curve.
            monotonic: false
            onEdited: function (edited) {
                fanPage.curvePoints = CurveMath.fromKantePoints(edited);
                scheduleApply();
            }
        }

        // System style: the Canvas editor. It assigns `points` itself on an edit, which ends a
        // plain binding; this one goes on, or the editor kept the curve of another fan.
        Binding {
            target: curveEditor
            property: "points"
            value: fanPage.curvePoints
        }
        CurveEditor {
            id: curveEditor
            objectName: "curveEditor"
            visible: !KanteStyle.active
            Layout.fillWidth: true
            Layout.preferredHeight: Kirigami.Units.gridUnit * 12
            liveMarkers: fanPage.curveLiveMarkers
            onPointsChanged: {
                // A var array assignment always re-emits pointsChanged, so
                // every config reseed re-fires this handler with identical
                // content; scheduling a save here loops saveConfig ->
                // loadConfig -> reseed at ~1 POST per debounce interval.
                if (JSON.stringify(points) === JSON.stringify(fanPage.curvePoints)) return;
                fanPage.curvePoints = points;
                scheduleApply();
            }
        }

        SensorPicker {
            Layout.fillWidth: true
            visible: availableSensors.length > 0
            sensors: availableSensors
            selected: selectedSensors
            onPicked: function(names) {
                selectedSensors = names;
                applyMode();
            }
        }

    }

    AdvancedSection {
        id: advanced
        objectName: "advanced"
        readonly property bool canMeasure: fanMode === "manual" && root.serviceApi >= Api.CALIBRATION_API
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        Layout.rightMargin: Kirigami.Units.smallSpacing
        visible: fanMode === "curve" || canMeasure
        summary: {
            if (fanMode === "manual") return i18n("Measure speeds");
            if (activeFan !== PerFan.ALL) return i18n("Hysteresis, step size");
            return i18n("Hysteresis, step size, polling");
        }

        // Two pairs per row when wide; in the popup (432 px) they would push
        // the page past its edge.
        CurveSettings {
            Layout.fillWidth: true
            visible: fanMode === "curve"
            enabled: editable
            opacity: editable ? 1 : 0.4
            columns: fanPage.width >= fanPage.wideControlsWidth ? 4 : 2
            hysteresisC: fanPage.hysteresisC
            rateLimitPctPerStep: fanPage.rateLimitPctPerStep
            rateLimitDownEnabled: fanPage.rateLimitDownEnabled
            rateLimitDownPctPerStep: fanPage.rateLimitDownPctPerStep
            pollMs: fanPage.pollMs
            // One interval for all fans, so not among a fan's own settings.
            pollShown: activeFan === PerFan.ALL
            onEdited: function(name, value) {
                fanPage[name] = value;
                applyMode();
            }
        }

        KantePlasmaButton {
            objectName: "calibrateButton"
            visible: advanced.canMeasure
            enabled: configLoaded
            text: calibration ? i18n("Measure speeds again…") : i18n("Measure speeds…")
            onClicked: calibrationDialog.open()
        }
    }

    Item { Layout.fillHeight: true }
}
