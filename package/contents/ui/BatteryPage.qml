import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.plasma.extras as PlasmaExtras
import org.kde.kirigami as Kirigami

import "Kante"
import "KantePlasma"
import "js/Battery.js" as Battery

ColumnLayout {
    id: batteryPage
    spacing: Kirigami.Units.smallSpacing

    property var battery: root.powerData ? root.powerData.battery : null

    // "Charge full once" is running; undefined: the service cannot do it (before 1.5).
    readonly property var fullCharge: battery ? battery.full_charge : undefined

    // Settings as the service sends them; null or 0 there: no limit set, shown as the maximum.
    property bool clEnabled: false
    property int clValue: 100
    property bool rateEnabled: false
    property real rateC: 1.0
    property var socThresholdPct: null // null: no threshold, as the service sends it

    property bool configLoaded: false
    property bool applyGuard: false // suppress re-apply while seeding from server state

    Component.onCompleted: {
        if (root.configData) seedFromConfig(root.configData);
    }

    Connections {
        target: root
        // A waiting edit stays; its save brings the settings again.
        function onConfigDataChanged() {
            if (!chargeLimitDebounce.running && !rateLimitDebounce.running) seedFromConfig(root.configData);
        }
    }

    function seedFromConfig(data) {
        if (!data || !data.battery) return;
        applyGuard = true;
        var bat = data.battery;
        if (bat.charge_limit_max_pct) {
            clEnabled = !!bat.charge_limit_max_pct.enabled;
            clValue = bat.charge_limit_max_pct.value || 100;
        }
        if (bat.charge_rate_c) {
            rateEnabled = !!bat.charge_rate_c.enabled;
            rateC = bat.charge_rate_c.value || 1.0;
        }
        socThresholdPct = bat.charge_rate_soc_threshold_pct ?? null;
        configLoaded = true;
        applyGuard = false;
    }

    function applyChargeLimit() {
        if (applyGuard) return;
        root.saveConfig({
            battery: {
                charge_limit_max_pct: {
                    enabled: clEnabled,
                    value: Math.max(25, Math.min(100, clValue))
                }
            }
        });
    }

    function applyRateLimit() {
        if (applyGuard) return;
        var value = rateEnabled ? Math.max(0.05, Math.min(1.0, rateC)) : 1.0;
        var patch = {
            battery: {
                charge_rate_c: {
                    enabled: rateEnabled,
                    value: value
                },
                charge_rate_soc_threshold_pct: socThresholdPct
            }
        };
        root.saveConfig(patch);
    }

    // Coalesce rapid slider drags into a single request each
    Timer {
        id: chargeLimitDebounce
        interval: 350
        onTriggered: applyChargeLimit()
    }
    Timer {
        id: rateLimitDebounce
        interval: 350
        onTriggered: applyRateLimit()
    }
    function scheduleChargeLimitApply() { chargeLimitDebounce.restart(); }
    function scheduleRateLimitApply() { rateLimitDebounce.restart(); }

    // "+12.00 W" charging, "-8.00 W" discharging, else why nothing flows.
    function powerText() {
        switch (Battery.state(battery)) {
        case Battery.State.CHARGING: return wattsText("+");
        case Battery.State.DISCHARGING: return wattsText("-");
        case Battery.State.LIMIT_REACHED: return i18n("Not charging, limit reached");
        case Battery.State.FULL: return i18n("Full");
        case Battery.State.IDLE: return i18n("Not charging");
        default: return "—";
        }
    }

    function wattsText(sign) {
        var watts = Battery.watts(battery);
        return watts === Battery.UNKNOWN_VALUE ? "—" : sign + watts.toFixed(2) + " W";
    }

    function durationText(minutes) {
        if (minutes < 60) {
            return i18n("about %1 min", minutes);
        }
        var hours = Math.floor(minutes / 60);
        return minutes % 60 === 0 ? i18n("about %1 h", hours) : i18n("about %1 h %2 min", hours, minutes % 60);
    }

    // --- Info bar ---
    Kirigami.FormLayout {
        Layout.fillWidth: true
        Layout.margins: Kirigami.Units.smallSpacing

        PlasmaComponents.Label {
            Kirigami.FormData.label: i18n("State of Charge:")
            text: battery && Battery.known(battery.percentage) ? battery.percentage + "%" : "—"
        }

        PlasmaComponents.Label {
            Kirigami.FormData.label: i18n("Power:")
            text: batteryPage.powerText()
        }

        PlasmaComponents.Label {
            objectName: "timeLeft"
            readonly property real minutes: Battery.minutesLeft(batteryPage.battery)
            visible: minutes !== Battery.UNKNOWN_VALUE
            Kirigami.FormData.label: Battery.state(batteryPage.battery) === Battery.State.CHARGING
                ? i18n("%1% in:", Battery.target(batteryPage.battery)) : i18n("Empty in:")
            text: visible ? batteryPage.durationText(Battery.roundMinutes(minutes)) : ""
        }

        PlasmaComponents.Label {
            Kirigami.FormData.label: i18n("Health:")
            text: {
                if (!battery || !battery.design_capacity_mah || !battery.last_full_charge_capacity_mah) return "—";
                var pct = Math.round((battery.last_full_charge_capacity_mah / battery.design_capacity_mah) * 100);
                return pct + "%";
            }
        }

        PlasmaComponents.Label {
            Kirigami.FormData.label: i18n("Cycles:")
            text: battery && Battery.known(battery.cycle_count) ? battery.cycle_count : "—"
        }

        PlasmaComponents.Label {
            Kirigami.FormData.label: i18n("Charge Limit:")
            text: battery && Battery.known(battery.charge_limit_max_pct) ? battery.charge_limit_max_pct + "%" : "—"
        }

        PlasmaComponents.Label {
            Kirigami.FormData.label: i18n("AC:")
            text: battery && Battery.known(battery.ac_present) ? (battery.ac_present ? i18n("Plugged in") : i18n("On battery")) : "—"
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
            text: i18n("Loading battery configuration…")
            opacity: 0.6
        }
    }

    // --- Charge Limit Control ---
    KantePlasmaHeading {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        level: 5
        text: i18n("Charge Limit")
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.smallSpacing
        enabled: configLoaded
        opacity: configLoaded ? 1 : 0.4
        Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }

        QQC2.CheckBox {
            KanteCheckSkin { control: parent }
            id: clCheck
            checked: clEnabled
            onToggled: {
                clEnabled = checked;
                applyChargeLimit();
            }
        }

        QQC2.Slider {
            KanteSliderSkin { control: parent }
            Layout.fillWidth: true
            from: 25
            to: 100
            stepSize: 5
            value: clValue
            enabled: clEnabled
            onMoved: {
                clValue = Math.round(value);
                scheduleChargeLimitApply();
            }
        }

        PlasmaComponents.Label {
            text: clValue + "%"
            Layout.minimumWidth: Kirigami.Units.gridUnit * 2.5
        }
    }

    // Once to 100 %, e.g. before a trip; the service puts the limit back by itself.
    RowLayout {
        objectName: "fullChargeRow"
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.smallSpacing
        visible: batteryPage.fullCharge !== undefined && clEnabled && clValue < 100

        KantePlasmaButton {
            objectName: "fullChargeButton"
            text: batteryPage.fullCharge ? i18n("Cancel") : i18n("Charge full once")
            enabled: !!battery && (!!battery.full_charge || (!!battery.ac_present && !(battery.percentage >= 100)))
            onClicked: batteryPage.fullCharge ? root.cancelFullCharge() : root.startFullCharge()
        }

        PlasmaComponents.Label {
            Layout.fillWidth: true
            wrapMode: Text.Wrap
            text: {
                if (batteryPage.fullCharge) return i18n("Charging to 100%, then back to %1%. Unplugging or waking up from sleep ends it.", clValue);
                if (!battery || !battery.ac_present) return i18n("Connect the charger first.");
                return battery.percentage >= 100 ? i18n("The battery is full.") : i18n("Then back to %1%.", clValue);
            }
        }
    }

    // --- Charge Rate Control ---
    KantePlasmaHeading {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.smallSpacing
        level: 5
        text: i18n("Charge Rate Limit")
        HoverHandler { id: chargeRateHeadingHover }
        QQC2.ToolTip.visible: chargeRateHeadingHover.hovered
        QQC2.ToolTip.delay: 500
        QQC2.ToolTip.text: i18n("Limits charging speed in \"C-rate\": 1.0C charges the battery in about an hour, 0.5C in about two. Slower charging generates less heat and can extend battery lifespan.")
    }

    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing
        Layout.rightMargin: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.smallSpacing
        enabled: configLoaded
        opacity: configLoaded ? 1 : 0.4
        Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }

        QQC2.CheckBox {
            KanteCheckSkin { control: parent }
            checked: rateEnabled
            onToggled: {
                rateEnabled = checked;
                applyRateLimit();
            }
        }

        QQC2.Slider {
            KanteSliderSkin { control: parent }
            Layout.fillWidth: true
            from: 0.05
            to: 1.0
            stepSize: 0.05
            value: rateC
            enabled: rateEnabled
            onMoved: {
                rateC = Math.round(value * 20) / 20;
                scheduleRateLimitApply();
            }
        }

        PlasmaComponents.Label {
            text: rateC.toFixed(2) + " C"
            Layout.minimumWidth: Kirigami.Units.gridUnit * 3
        }
    }

    // SoC threshold
    RowLayout {
        Layout.fillWidth: true
        Layout.leftMargin: Kirigami.Units.largeSpacing * 2
        Layout.rightMargin: Kirigami.Units.largeSpacing
        visible: rateEnabled
        spacing: Kirigami.Units.smallSpacing

        PlasmaComponents.Label {
            text: i18n("SoC threshold:")
        }

        QQC2.SpinBox {
            KanteFieldSkin { control: parent }
            objectName: "socThresholdField"
            from: 0
            to: 100
            value: socThresholdPct ?? 0
            editable: true
            onValueModified: {
                socThresholdPct = value > 0 ? value : null;
                applyRateLimit();
            }
        }

        PlasmaComponents.Label { text: "%" }

        KantePlasmaButton {
            objectName: "socThresholdClear"
            text: i18n("Clear")
            visible: socThresholdPct !== null
            onClicked: {
                socThresholdPct = null;
                applyRateLimit();
            }
        }
    }

    Item { Layout.fillHeight: true }
}
