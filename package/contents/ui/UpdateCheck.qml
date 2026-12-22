import QtQuick

import "Kante"
import "js/Build.js" as Build

// Looks for a newer FrameWidge at most once a day, a failed try included: KanteUpdateCheck
// alone repeats a failed one every hour. So this stamps the time before it asks; the stamp
// lies in `memory`, KanteUpdateCheck's own record, and keeps that from asking by itself.
QtObject {
    id: updateCheck

    readonly property int dayMs: 24 * 60 * 60 * 1000
    // The first look waits for the network after login.
    readonly property int startDelayMs: 60 * 1000
    readonly property int tickMs: 60 * 60 * 1000

    // The user's setting.
    property bool allowed: true
    property alias version: check.version
    // Last answer (JSON), kept in the widget's settings.
    property alias memory: check.memory
    property alias url: check.url

    readonly property alias available: check.available
    readonly property alias latestVersion: check.latestVersion
    readonly property alias latestUrl: check.latestUrl

    // Set with the first stamp; before it KanteUpdateCheck must not run.
    property bool stamped: false

    readonly property KanteUpdateCheck check: KanteUpdateCheck {
        id: check
        project: "framewidge"
        enabled: updateCheck.stamped && updateCheck.allowed && Build.UPDATE_CHECK
    }

    readonly property Timer timer: Timer {
        interval: updateCheck.stamped ? updateCheck.tickMs : updateCheck.startDelayMs
        running: updateCheck.allowed && Build.UPDATE_CHECK
        repeat: true
        onTriggered: updateCheck.look()
    }

    // Hides the hint until the next version.
    function dismiss() { check.dismiss(); }

    function look() {
        if (!allowed || !Build.UPDATE_CHECK) return;

        var saved = {};
        try {
            saved = JSON.parse(memory) || {};
        } catch (e) {
            // Empty before the first look.
        }

        var age = Date.now() - (saved.at || 0);
        // abs: a stamp far ahead is from before the clock was set back.
        var due = Math.abs(age) >= dayMs || saved.from !== version;
        if (due) {
            saved.at = Date.now();
            saved.from = version;
            memory = JSON.stringify(saved);
        }
        stamped = true;
        check.check(due);
    }
}
