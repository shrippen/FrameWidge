import QtQuick
import QtTest

import "../../package/contents/ui" as UI

// The hint for a missing, outdated or tool-less service, as each style draws it.
Item {
    id: root
    width: 420
    height: 600

    property bool serviceOnline: true
    property bool serviceCurrent: true
    property bool cliPresent: true
    property string serviceVersion: "1.3.0"

    function i18n(text, arg) { return arg === undefined ? text : text.replace("%1", arg); }

    Component { id: systemHint; UI.OfflineHint { width: 420; height: 600 } }
    Component { id: kanteHint; UI.OfflineHintKante { width: 420; height: 600 } }

    TestCase {
        name: "OfflineHint"
        when: windowShown

        readonly property string install: "curl -fsSL https://raw.githubusercontent.com/shrippen/FrameWidge/main/install.sh | bash"
        readonly property string start: "sudo systemctl enable --now framewidged"

        // Every text the user can see below `item`, one per line.
        function shownTexts(item) {
            if (!item.visible) return "";
            var texts = typeof item.text === "string" ? item.text + "\n" : "";
            for (var i = 0; i < item.children.length; i++) {
                texts += shownTexts(item.children[i]);
            }
            return texts;
        }

        function test_hint_data() {
            var states = [
                { state: "unreachable", online: false, current: false, title: "Service Not Reachable", shows: [install, start, "Install:"], hides: ["Update:"] },
                { state: "outdated", online: true, current: false, title: "Service Out of Date", shows: [install, "Update:", "framewidged 1.3.0"], hides: [start] },
                { state: "no tool", online: true, current: true, title: "framework_tool Not Found", shows: ["Check the service logs"], hides: [install, start] }
            ];
            var rows = [];
            states.forEach(function(s) {
                rows.push(Object.assign({ tag: "System, " + s.state, hint: systemHint }, s));
                rows.push(Object.assign({ tag: "Kante, " + s.state, hint: kanteHint }, s));
            });
            return rows;
        }

        function test_hint(row) {
            root.serviceOnline = row.online;
            root.serviceCurrent = row.current;
            root.cliPresent = false;
            var hint = createTemporaryObject(row.hint, root);
            var texts = shownTexts(hint).toLowerCase();

            row.shows.concat([row.title]).forEach(function(t) { verify(texts.indexOf(t.toLowerCase()) >= 0, "shows " + t + ", has " + texts); });
            row.hides.forEach(function(t) { verify(texts.indexOf(t.toLowerCase()) < 0, "hides " + t); });
        }
    }
}
