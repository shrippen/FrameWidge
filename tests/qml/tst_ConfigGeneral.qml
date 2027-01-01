import QtQuick
import QtTest

import "../../package/contents/ui" as UI

// The general settings page.
Item {
    id: root
    width: 600
    height: 900

    function i18n(text) { return text; }

    Component { id: pageComponent; UI.ConfigGeneral { width: 600; height: 900 } }

    // The value main.xml ships for `name`.
    function defaultOf(name) {
        var request = new XMLHttpRequest();
        request.open("GET", Qt.resolvedUrl("../../package/contents/config/main.xml"), false);
        request.send();
        var entry = new RegExp('<entry name="' + name + '"[^]*?<default>([^<]*)</default>');
        return entry.exec(request.responseText)[1];
    }

    TestCase {
        name: "ConfigGeneral"
        when: windowShown

        // The tray value froze with the popup closed: off as shipped.
        function test_backgroundPolling_onAsShipped() {
            compare(root.defaultOf("debugBackgroundPolling"), "true");
        }

        // Beside the poll interval, no longer under "Debug".
        function test_backgroundPolling_onGeneralPage() {
            var page = createTemporaryObject(pageComponent, root);
            verify(page.hasOwnProperty("cfg_debugBackgroundPolling"));
        }

        // Icon only: the dots on the icon and in the popup still use the temperature bands.
        function test_iconOnly_keepsTemperatureBands() {
            var page = createTemporaryObject(pageComponent, root);
            var display = findChild(page, "displayCombo");
            display.currentIndex = display.indexOfValue("icon");

            compare(findChild(page, "tempBands").visible, true, "temperature bands");
            compare(findChild(page, "rpmBands").visible, false, "fan speed bands");
            compare(findChild(page, "socBands").visible, false, "battery bands");
        }
    }
}
