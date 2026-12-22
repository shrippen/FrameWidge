import QtQuick
import QtTest

import "../../package/contents/ui" as UI

// The look for a new version. No test reaches the network: nothing listens on `deadUrl`.
Item {
    id: root

    readonly property string deadUrl: "http://127.0.0.1:9/versions.json"

    Component { id: checkComponent; UI.UpdateCheck { version: "1.4.1"; url: root.deadUrl } }

    Component { id: defaultComponent; UI.UpdateCheck { allowed: false } }

    TestCase {
        name: "UpdateCheck"

        readonly property string newer: JSON.stringify({ format: 1, projects: { framewidge: { version: "1.5", date: "2027-01-01", url: "https://example.org/1.5" } } })

        // A request is on its way.
        function asking(update) { return update.check._request !== null; }

        function test_failedLook_isNotRepeatedTheSameDay() {
            var update = createTemporaryObject(checkComponent, root);
            update.look();
            compare(asking(update), true, "the first look asks");
            tryVerify(function() { return !asking(update); }, 3000);

            update.look();
            compare(asking(update), false, "no second try the same day");
            update.check.check(false); // KanteUpdateCheck's own hourly timer
            compare(asking(update), false, "nor by KanteUpdateCheck itself");
        }

        function test_failedLook_isNotRepeatedAfterARestart() {
            var first = createTemporaryObject(checkComponent, root);
            first.look();
            tryVerify(function() { return !asking(first); }, 3000);

            var second = createTemporaryObject(checkComponent, root, { memory: first.memory });
            wait(50); // its timers start
            compare(asking(second), false);
            second.look();
            compare(asking(second), false);
        }

        function test_asksAgainAfterADay() {
            var yesterday = JSON.stringify({ at: Date.now() - 25 * 60 * 60 * 1000, from: "1.4.1" });
            var update = createTemporaryObject(checkComponent, root, { memory: yesterday });
            update.look();
            compare(asking(update), true);
        }

        function test_clockSetBack_asksAgain() {
            var ahead = JSON.stringify({ at: Date.now() + 365 * 24 * 60 * 60 * 1000, from: "1.4.1" });
            var update = createTemporaryObject(checkComponent, root, { memory: ahead });
            update.look();
            compare(asking(update), true);
        }

        function test_switchedOff_neverAsks() {
            var update = createTemporaryObject(checkComponent, root, { allowed: false });
            update.look();
            compare(asking(update), false);
            compare(update.timer.running, false);
            compare(update.memory, "");
        }

        function test_newerVersion_isOfferedUntilDismissed() {
            var update = createTemporaryObject(checkComponent, root);
            update.look();
            update.check.receive(newer);
            compare(update.available, true);
            compare(update.latestVersion, "1.5");

            update.dismiss();
            compare(update.available, false);
        }

        // Nothing about the user or the laptop goes out: a fixed address, no parameters.
        function test_addressIsFixed() {
            var update = createTemporaryObject(defaultComponent, root);
            compare(update.url, "https://shrippen.github.io/versions.json");
        }
    }
}
