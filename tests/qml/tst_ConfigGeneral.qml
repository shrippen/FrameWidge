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

    TestCase {
        name: "ConfigGeneral"
        when: windowShown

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
