import QtQuick
import QtTest

import "../../package/contents/ui" as UI

// The heat warning up to its text; when it comes is tst_TempAlert.qml's part.
Item {
    id: root

    function i18n(text) {
        for (var i = 1; i < arguments.length; i++) {
            text = text.replace("%" + i, arguments[i]);
        }
        return text;
    }

    Component { id: warningComponent; UI.TempWarning { limitC: 90; seconds: 0 } }

    TestCase {
        name: "TempWarning"

        function test_textNamesTheReading() {
            var warning = createTemporaryObject(warningComponent, root, { active: true });
            warning.reading(97.4);
            verify(warning.notification.text.indexOf("now 97 °C") >= 0, warning.notification.text);
        }

        function test_offOrUnknown_doesNothing_data() {
            return [{ tag: "off", active: false, temp: 97 }, { tag: "unknown", active: true, temp: -1 }];
        }

        function test_offOrUnknown_doesNothing(row) {
            var warning = createTemporaryObject(warningComponent, root, { active: row.active });
            warning.reading(row.temp);
            compare(warning.notification.text, "");
            compare(warning.state.lastMs, 0);
        }
    }
}
