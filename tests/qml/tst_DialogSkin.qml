import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Window
import QtTest

import "../../package/contents/ui" as UI
import "../../package/contents/ui/Kante"

// The standard buttons of a dialog work in the Kante style too.
Item {
    id: root
    width: 500
    height: 400

    function i18n(text) { return text; }

    Component { id: dialogComponent; UI.SavePresetDialog {} }
    SignalSpy { id: acceptedSpy; signalName: "accepted" }
    SignalSpy { id: rejectedSpy; signalName: "rejected" }

    TestCase {
        name: "DialogSkin"
        when: windowShown

        function cleanup() { KanteStyle.kind = KanteStyle.Kind.System; }

        function button(item, role) {
            if (item.QQC2.DialogButtonBox.buttonRole === role && item.clicked) { return item; }
            for (var i = 0; i < item.children.length; i++) {
                var found = button(item.children[i], role);
                if (found) { return found; }
            }
            return null;
        }

        function test_buttons_data() {
            return [
                { tag: "save", role: QQC2.DialogButtonBox.AcceptRole, accepted: 1, rejected: 0 },
                { tag: "cancel", role: QQC2.DialogButtonBox.RejectRole, accepted: 0, rejected: 1 }
            ];
        }

        function test_buttons(row) {
            KanteStyle.kind = KanteStyle.Kind.Kante;
            verify(KanteStyle.themed);
            var dialog = createTemporaryObject(dialogComponent, root);
            acceptedSpy.target = dialog; rejectedSpy.target = dialog;
            acceptedSpy.clear(); rejectedSpy.clear();
            dialog.openFor({ name: "X", activity_id: "", power_source: null });
            tryCompare(dialog, "opened", true);
            waitForRendering(root);
            var b = button(dialog.footer, row.role);
            verify(b, "button");
            mouseClick(b);
            compare(acceptedSpy.count, row.accepted);
            compare(rejectedSpy.count, row.rejected);
            tryCompare(dialog, "visible", false);
        }
    }
}
