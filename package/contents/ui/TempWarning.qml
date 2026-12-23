import QtQuick
import org.kde.notification

import "js/TempAlert.js" as TempAlert

// Tells the user when the CPU stays hotter than the limit set (js/TempAlert.js decides when).
QtObject {
    id: warning

    property bool active: false
    property int limitC: 0
    property int seconds: 0

    property var state: TempAlert.start()

    readonly property Notification notification: Notification {
        componentName: "plasma_workspace"
        eventId: "warning"
        iconName: "temperature-warm"
        title: i18n("Framework laptop is hot")
    }

    // Off or changed: count from anew.
    onActiveChanged: state = TempAlert.start()
    onLimitCChanged: state = TempAlert.start()

    // Every new temperature in °C.
    function reading(temp) {
        if (!active || temp < 0) return;

        var result = TempAlert.step(state, temp, Date.now(), { c: limitC, seconds: seconds });
        state = result.state;
        if (!result.warn) return;

        notification.text = i18n("The CPU has been above %1 °C for %2 seconds, now %3 °C. Check the fan curve and the vents.", limitC, seconds, Math.round(temp));
        notification.sendEvent();
    }
}
