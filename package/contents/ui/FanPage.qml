import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami

import org.kde.activities as Activities

import "Kante"
import "KantePlasma"
import "js/Api.js" as Api
import "js/ColorGrading.js" as ColorGrading
import "js/CurveMath.js" as CurveMath
import "js/PerFan.js" as PerFan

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

    // Below it a warning: too little air for a laptop under load.
    readonly property int lowDutyPct: 20

    // Live data
    property int liveRpm: activeFan !== PerFan.ALL && activeFan < fanCount ? root.thermalData.fans[activeFan].rpm : root.fanRpm
    property real liveTemp: root.cpuTemp

    // Relative luminance of the theme background, used to tune each
    // marker's color the same way SensorsPage tunes its chart lines.
    readonly property bool darkTheme: ColorGrading.isDark(Kirigami.Theme.backgroundColor)

    // One live marker per sensor actually feeding this curve, colored to
    // match that sensor's line in the Sensors tab. Falls back to a single
    // generic "CPU" marker when no sensor is selected yet.
    readonly property var curveLiveMarkers: {
        if (selectedSensors.length === 0) {
            return liveTemp >= 0 ? [{ label: "", temp: liveTemp, color: "" }] : [];
        }
        if (!root.thermalData || !root.thermalData.temps) return [];
        var temps = root.thermalData.temps;
        var markers = [];
        for (var i = 0; i < selectedSensors.length; i++) {
            var name = selectedSensors[i];
            var v = temps[name];
            if (v === undefined) continue;
            var color = ColorGrading.sensorColor(name, availableSensors, darkTheme, KanteStyle.active ? KanteStyle.dataColor : null);
            markers.push({ label: name, temp: v, color: color });
        }
        return markers;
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
    // Stored by the service in fan.presets ({ name, curve, activity_id,
    // power_source }): it applies a preset tagged with a power source by
    // itself when the laptop is plugged in or unplugged. Activities are a
    // session matter, so the widget switches those (below).
    property var presets: []
    property int selectedPresetIndex: -1
    readonly property var powerSources: ["", "ac", "battery"]

    function persistPresets(updated) {
        presets = updated;
        root.saveConfig({ fan: { presets: updated } });
    }

    // activityId: an id from availableActivities or ""; powerSource: "ac", "battery" or "".
    function saveCurrentAsPreset(name, activityId, powerSource) {
        var preset = {
            name: name,
            curve: buildCurveConfig(),
            activity_id: activityId || "",
            power_source: powerSource || null
        };
        // One preset per power source: the new one takes the tag over.
        var updated = presets.map(function(p) {
            if (!powerSource || p.power_source !== powerSource) return p;
            var untagged = Object.assign({}, p);
            untagged.power_source = null;
            return untagged;
        });
        var existingIndex = updated.findIndex(function(p) { return p.name === name; });
        if (existingIndex >= 0) updated[existingIndex] = preset;
        else updated.push(preset);
        persistPresets(updated);
        selectedPresetIndex = updated.findIndex(function(p) { return p.name === name; });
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

    function deletePreset(index) {
        if (index < 0 || index >= presets.length) return;
        var updated = presets.slice();
        updated.splice(index, 1);
        persistPresets(updated);
        selectedPresetIndex = -1;
    }

    // Presets of FrameWidge 1.2 and older lived in the widget's KConfig
    // (fanCurvePresetsJson, flat curve fields). Moved into the service once;
    // a name the service already has wins.
    function migrateLocalPresets(servicePresets) {
        var local = [];
        try {
            local = JSON.parse(plasmoid.configuration.fanCurvePresetsJson || "[]");
        } catch (e) {
            local = [];
        }
        if (!Array.isArray(local) || local.length === 0) return;

        var merged = servicePresets.slice();
        local.forEach(function(p) {
            if (!p.name || merged.some(function(s) { return s.name === p.name; })) return;
            var curve = {
                points: p.points || [],
                hysteresis_c: p.hysteresis_c !== undefined ? p.hysteresis_c : 2,
                rate_limit_pct_per_step: Math.max(1, p.rate_limit_pct_per_step || 100),
                poll_ms: p.poll_ms || 2000,
                sensors: p.sensors || []
            };
            if (p.rate_limit_down_enabled) curve.rate_limit_down_pct_per_step = p.rate_limit_down_pct_per_step;
            merged.push({ name: p.name, curve: curve, activity_id: p.activity_id || "", power_source: null });
        });
        root.saveConfig({ fan: { presets: merged } }, function(ok) {
            if (ok) plasmoid.configuration.fanCurvePresetsJson = "";
        });
    }

    function powerSourceLabel(source) {
        if (source === "ac") return i18n("Plugged in");
        if (source === "battery") return i18n("On battery");
        return "";
    }

    function activityNameFor(activityId) {
        for (var i = 0; i < availableActivities.length; i++) {
            if (availableActivities[i].id === activityId) return availableActivities[i].name;
        }
        return "";
    }

    // --- Activity-based auto-activation ---
    // Verified empirically against a live session (ActivityModel's "id"/
    // "name"/"current" roles match org.kde.ActivityManager's D-Bus
    // CurrentActivity/ActivityName exactly) rather than assumed from docs,
    // since a wrong guess here would silently never fire.
    property var availableActivities: [] // [{id, name}]
    property string currentActivityId: ""

    onCurrentActivityIdChanged: {
        if (!currentActivityId) return;
        for (var i = 0; i < presets.length; i++) {
            if (presets[i].activity_id && presets[i].activity_id === currentActivityId) {
                selectedPresetIndex = i;
                applyPreset(i);
                break;
            }
        }
    }

    Activities.ActivityModel { id: activityModel }

    Instantiator {
        id: activityInstantiator
        model: activityModel
        delegate: QtObject {
            readonly property string activityId: model.id
            readonly property string activityName: model.name
            readonly property bool isCurrent: model.current
            onIsCurrentChanged: if (isCurrent) fanPage.currentActivityId = activityId
            Component.onCompleted: if (isCurrent) fanPage.currentActivityId = activityId
        }
        onObjectAdded: fanPage.rebuildAvailableActivities()
        onObjectRemoved: fanPage.rebuildAvailableActivities()
    }

    function rebuildAvailableActivities() {
        var list = [];
        for (var i = 0; i < activityInstantiator.count; i++) {
            var obj = activityInstantiator.objectAt(i);
            if (obj) list.push({ id: obj.activityId, name: obj.activityName || i18n("(unnamed activity)") });
        }
        availableActivities = list;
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
        function onConfigDataChanged() { seedFromConfig(root.configData); }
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

    Kirigami.Separator { Layout.fillWidth: true }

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
            if (fanMode !== "manual") return "";
            if (root.thermalData && root.thermalData.heat_guard) return i18n("Too hot: the laptop controls the fans until it has cooled down.");
            if (manualDutyPct >= lowDutyPct) return "";
            // Services before 1.5 do not step in.
            return root.thermalData && root.thermalData.heat_guard !== undefined
                ? i18n("So slow the laptop can get hot. From 90 °C on it controls the fans itself.")
                : i18n("So slow the laptop can get hot.");
        }
    }

    KantePlasmaButton {
        objectName: "calibrateButton"
        Layout.leftMargin: Kirigami.Units.largeSpacing
        visible: fanMode === "manual" && root.serviceApi >= Api.CALIBRATION_API
        enabled: configLoaded
        text: calibration ? i18n("Measure speeds again…") : i18n("Measure speeds…")
        onClicked: calibrationDialog.open()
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

        // Hysteresis, rate limits, poll: label | spin box pairs, two pairs
        // per row when wide, one pair per row in the popup (432 px), where
        // two pairs would push the page past its edge.
        GridLayout {
            Layout.fillWidth: true
            columns: fanPage.width >= fanPage.wideControlsWidth ? 4 : 2
            columnSpacing: Kirigami.Units.largeSpacing
            rowSpacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Label { text: i18n("Hysteresis (°C):") }
            QQC2.SpinBox {
                KanteFieldSkin { control: parent }
                from: 0
                to: 20
                value: hysteresisC
                editable: true
                onValueModified: {
                    hysteresisC = value;
                    applyMode();
                }
            }

            PlasmaComponents.Label { text: i18n("Rate limit (%/step):") }
            QQC2.SpinBox {
                KanteFieldSkin { control: parent }
                from: 1
                to: 100
                value: rateLimitPctPerStep
                editable: true
                onValueModified: {
                    rateLimitPctPerStep = value;
                    applyMode();
                }
            }

            QQC2.CheckBox {
                KanteCheckSkin { control: parent }
                text: i18n("Separate down rate:")
                checked: rateLimitDownEnabled
                onToggled: {
                    rateLimitDownEnabled = checked;
                    applyMode();
                }
            }
            QQC2.SpinBox {
                KanteFieldSkin { control: parent }
                from: 1
                to: 100
                value: rateLimitDownPctPerStep
                enabled: rateLimitDownEnabled
                editable: true
                onValueModified: {
                    rateLimitDownPctPerStep = value;
                    applyMode();
                }
            }

            // One interval for all fans, so not among a fan's own settings.
            PlasmaComponents.Label {
                visible: activeFan === PerFan.ALL
                text: i18n("Poll (ms):")
            }
            QQC2.SpinBox {
                objectName: "pollField"
                visible: activeFan === PerFan.ALL
                KanteFieldSkin { control: parent }
                from: 100
                to: 10000
                stepSize: 100
                value: pollMs
                editable: true
                onValueModified: {
                    pollMs = value;
                    applyMode();
                }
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

        // Presets
        RowLayout {
            Layout.fillWidth: true
            visible: activeFan === PerFan.ALL
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Label { text: i18n("Preset:") }

            QQC2.ComboBox {
                KanteFieldSkin { control: parent }
                id: presetCombo
                Layout.fillWidth: true
                model: presets.map(function(p) {
                    var tags = [];
                    if (p.activity_id) tags.push(activityNameFor(p.activity_id));
                    if (p.power_source) tags.push(powerSourceLabel(p.power_source));
                    return tags.length > 0 ? p.name + "  (→ " + tags.join(", ") + ")" : p.name;
                })
                currentIndex: selectedPresetIndex
                enabled: presets.length > 0
                displayText: currentIndex >= 0 ? currentText : i18n("(none selected)")
                onActivated: function(index) { selectedPresetIndex = index; }
            }

            KantePlasmaButton {
                icon.name: "dialog-ok-apply"
                text: i18n("Load")
                enabled: selectedPresetIndex >= 0
                onClicked: applyPreset(selectedPresetIndex)
            }

            KantePlasmaButton {
                icon.name: "document-save"
                text: i18n("Save as…")
                onClicked: {
                    presetNameField.text = selectedPresetIndex >= 0 ? presets[selectedPresetIndex].name : "";
                    savePresetDialog.open();
                }
            }

            KantePlasmaButton {
                icon.name: "edit-delete"
                enabled: selectedPresetIndex >= 0
                QQC2.ToolTip.text: i18n("Delete preset")
                QQC2.ToolTip.visible: hovered
                QQC2.ToolTip.delay: 500
                onClicked: deletePreset(selectedPresetIndex)
            }
        }

        PlasmaComponents.Label {
            Layout.leftMargin: Kirigami.Units.smallSpacing
            visible: currentActivityId.length > 0
            text: i18n("Current activity: %1", activityNameFor(currentActivityId) || i18n("(unnamed)"))
            opacity: 0.6
            font.pointSize: Kirigami.Theme.smallFont.pointSize
        }
    }

    QQC2.Dialog {
        id: savePresetDialog
        title: i18n("Save Fan Curve Preset")
        modal: true
        standardButtons: QQC2.Dialog.Save | QQC2.Dialog.Cancel

        // Kante look of the dialog (nothing in the System style).
        readonly property QtObject kanteSkin: KanteDialogSkin { dialog: savePresetDialog }

        onAboutToShow: {
            // index 0 is the "no auto-activation" entry, so offset by one
            var existingActivity = selectedPresetIndex >= 0 ? presets[selectedPresetIndex].activity_id : "";
            var idx = 0;
            for (var i = 0; i < availableActivities.length; i++) {
                if (availableActivities[i].id === existingActivity) { idx = i + 1; break; }
            }
            activityCombo.currentIndex = idx;
            var existingSource = selectedPresetIndex >= 0 ? presets[selectedPresetIndex].power_source : "";
            powerSourceCombo.currentIndex = Math.max(0, powerSources.indexOf(existingSource || ""));
        }

        onAccepted: {
            if (presetNameField.text.length === 0) return;
            var activityId = activityCombo.currentIndex > 0 ? availableActivities[activityCombo.currentIndex - 1].id : "";
            saveCurrentAsPreset(presetNameField.text, activityId, powerSources[powerSourceCombo.currentIndex]);
        }

        ColumnLayout {
            spacing: Kirigami.Units.smallSpacing

            PlasmaComponents.Label {
                text: i18n("Saves the current curve, hysteresis, rate limit, and sensor selection under this name.")
                wrapMode: Text.WordWrap
                Layout.preferredWidth: Kirigami.Units.gridUnit * 16
                opacity: 0.7
            }

            QQC2.TextField {
                KanteFieldSkin { control: parent }
                id: presetNameField
                Layout.fillWidth: true
                placeholderText: i18n("Preset name")
                onAccepted: savePresetDialog.accept()
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents.Label { text: i18n("Auto-apply on activity:") }

                QQC2.ComboBox {
                    KanteFieldSkin { control: parent }
                    id: activityCombo
                    Layout.fillWidth: true
                    model: [i18n("(none)")].concat(availableActivities.map(function(a) { return a.name || i18n("(unnamed activity)"); }))
                }
            }

            RowLayout {
                Layout.fillWidth: true
                spacing: Kirigami.Units.smallSpacing

                PlasmaComponents.Label {
                    text: i18n("Auto-apply on power source:")
                    HoverHandler { id: powerSourceHover }
                    QQC2.ToolTip.visible: powerSourceHover.hovered
                    QQC2.ToolTip.delay: 500
                    QQC2.ToolTip.text: i18n("The service switches to this preset when the laptop is plugged in or unplugged, also while the widget is closed.")
                }

                QQC2.ComboBox {
                    KanteFieldSkin { control: parent }
                    id: powerSourceCombo
                    Layout.fillWidth: true
                    model: [i18n("(none)"), i18n("Plugged in"), i18n("On battery")]
                }
            }
        }
    }

    Item { Layout.fillHeight: true }
}
