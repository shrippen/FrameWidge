import QtQuick
import QtQuick.Layouts
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.kirigami as Kirigami

import "Kante"
import "js/Api.js" as Api
import "js/Battery.js" as Battery
import "js/ContextMenu.js" as ContextMenu
import "js/Readings.js" as Readings

PlasmoidItem {
    id: root

    // Style setting (0 System, 1 Kante, 2 Kante Light) -> KanteStyle.kind.
    // System draws the plain Plasma popup; see FullRepresentation.qml.
    Binding {
        target: KanteStyle
        property: "kind"
        value: plasmoid.configuration.visualStyle
    }

    // Service state
    property bool serviceOnline: false
    property bool cliPresent: false
    property string serviceVersion: ""
    // Health().api reaches Api.REQUIRED_API; below it the popup asks for an update.
    property bool serviceCurrent: true
    property int serviceApi: 0
    readonly property bool serviceReady: serviceOnline && serviceCurrent && cliPresent

    // Thermal data
    property var thermalData: null

    // Power data
    property var powerData: null

    // Config data
    ServiceConfig { id: serviceConfig }
    property alias configData: serviceConfig.values
    // Why the last change was refused; "" once one is saved or the hint is dismissed.
    property alias saveError: serviceConfig.saveError

    readonly property UpdateCheck updateCheck: UpdateCheck {
        version: Plasmoid.metaData.version
        allowed: plasmoid.configuration.updateCheck
        memory: plasmoid.configuration.updateMemory
        onMemoryChanged: plasmoid.configuration.updateMemory = memory
    }

    readonly property TempWarning tempWarning: TempWarning {
        active: plasmoid.configuration.tempAlert
        limitC: plasmoid.configuration.tempAlertC
        seconds: plasmoid.configuration.tempAlertSeconds
    }
    // Not cpuTemp: its binding may still hold the reading before.
    onThermalDataChanged: tempWarning.reading(Readings.cpuTemp(thermalData))

    readonly property ActivityPresets activityPresets: ActivityPresets {
        config: root.configData
        onSwitched: function(index, patch) { root.saveConfig(patch); }
    }

    readonly property ContextMenu contextMenu: ContextMenu {
        config: root.serviceReady ? root.configData : null
        battery: root.powerData ? root.powerData.battery : null
        onSaveRequested: function(patch) { root.saveConfig(patch); }
        onFullChargeRequested: function(on) { on ? root.startFullCharge() : root.cancelFullCharge(); }
    }
    Plasmoid.contextualActions: contextMenu.actions
    // Without background polling the settings are as old as the last look.
    Plasmoid.onContextualActionsAboutToShow: root.pollData()

    // Computed
    property real cpuTemp: Readings.cpuTemp(thermalData)
    property int fanRpm: Readings.fanRpm(thermalData)

    property int batterySoc: Battery.soc(powerData)

    Plasmoid.icon: Qt.resolvedUrl("icons/framewidge.svg")
    Plasmoid.backgroundHints: PlasmaCore.Types.DefaultBackground | PlasmaCore.Types.TranslucentBackground
    toolTipMainText: "FrameWidge"
    toolTipSubText: {
        if (!serviceOnline) return i18n("Service offline");
        if (!serviceCurrent) return i18n("Service out of date");
        if (!cliPresent) return i18n("framework_tool not found");
        var parts = [];
        if (cpuTemp >= 0) parts.push(i18n("CPU: %1 °C", Math.round(cpuTemp)));
        if (fanRpm >= 0) parts.push(i18n("Fan: %1 RPM", fanRpm));
        if (batterySoc >= 0) parts.push(i18n("Battery: %1%", batterySoc));
        var readings = parts.length > 0 ? parts.join(" | ") : i18n("Connected");
        var mode = ContextMenu.modeText(configData, function(text, arg) { return arg === undefined ? i18n(text) : i18n(text, arg); });
        return mode !== "" ? readings + "\n" + mode : readings;
    }

    switchWidth: Kirigami.Units.gridUnit * 20
    switchHeight: Kirigami.Units.gridUnit * 24

    compactRepresentation: CompactRepresentation {}
    fullRepresentation: FullRepresentation {}

    // Polling goes on with the popup closed (setting, on by default) to keep
    // the tray value current; the temperature warning needs it too. The idle
    // multiplier applies there: sub-2s precision isn't needed in the tray.
    readonly property int idlePollMultiplier: 5
    readonly property bool pollingActive: root.expanded || plasmoid.configuration.debugBackgroundPolling || tempWarning.active
    // The warning needs readings close enough together (TempAlert.MAX_GAP_MS).
    readonly property int warningPollMs: 10000
    readonly property int idlePollMs: Math.min(plasmoid.configuration.pollIntervalMs * idlePollMultiplier,
                                               tempWarning.active ? warningPollMs : Infinity)

    Timer {
        id: healthTimer
        interval: plasmoid.configuration.pollIntervalMs * (root.expanded ? 1 : root.idlePollMultiplier)
        // Also retry (at the slow idle rate) until the first data arrived:
        // at login the backend service may not be up yet when plasmashell
        // starts, and a single failed startup poll would otherwise leave
        // the overlay empty until the popup is opened.
        running: root.pollingActive || !root.serviceOnline || root.thermalData === null
        repeat: true
        triggeredOnStart: true
        onTriggered: root.pollHealth()
    }

    Timer {
        id: dataTimer
        interval: Math.max(1000, root.expanded ? plasmoid.configuration.pollIntervalMs : root.idlePollMs)
        running: root.serviceOnline && root.pollingActive
        repeat: true
        triggeredOnStart: true
        onTriggered: root.pollData()
    }

    // Refresh immediately on opening rather than waiting out whatever's
    // left of the slower idle interval.
    onExpandedChanged: {
        if (expanded) {
            pollHealth();
            pollData();
        }
    }

    function pollHealth() {
        Api.get("Health", function(ok, data) {
            var wasOnline = serviceOnline;
            if (ok && data) {
                serviceOnline = true;
                cliPresent = data.cli_present || false;
                serviceVersion = data.service_version || "";
                serviceApi = data.api || 0;
                serviceCurrent = Api.serviceCurrent(data);
                if (!serviceCurrent) return;
                if (!wasOnline || configData === null) loadConfig();
                // Without background polling nothing else fetches data
                // before the popup is first opened, leaving the tray
                // overlay empty after a plasmashell restart.
                if (thermalData === null || powerData === null) pollData();
            } else {
                serviceOnline = false;
                cliPresent = false;
            }
        });
    }

    function pollData() {
        if (!serviceReady) return;

        Api.get("Thermal", function(ok, data) {
            if (ok && data) thermalData = data;
        });

        Api.get("Power", function(ok, data) {
            if (ok && data) powerData = data;
        });

        // The service changes settings on its own too (a preset on plug or unplug).
        loadConfig();
    }

    function loadConfig() { serviceConfig.load(); }
    function saveConfig(patch, callback) { serviceConfig.save(patch, callback); }

    // name: one of powerData.profile.available
    function setPowerProfile(name, callback) {
        Api.setPowerProfile(name, function(ok, data, error) {
            serviceConfig.report(ok, error);
            if (ok) pollData();
            if (callback) callback(ok);
        });
    }

    function startFullCharge() { Api.startFullCharge(powerChanged); }
    function cancelFullCharge() { Api.cancelFullCharge(powerChanged); }

    // Reports a refused call and shows the state the service is in now.
    function powerChanged(ok, data, error) {
        serviceConfig.report(ok, error);
        if (ok) pollData();
    }

    Component.onCompleted: {
        pollHealth();
    }
}
