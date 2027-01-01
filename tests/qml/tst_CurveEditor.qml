import QtQuick
import QtTest

import "../../package/contents/ui" as UI
import "../../package/contents/ui/js/CurveMath.js" as CurveMath

// System-style CurveEditor: marker captions must stay clear of the
// point handles (a handle drawn over "CPU 58°" left "U 58°").
Item {
    id: root
    width: 420
    height: 220

    function i18n(text) { return text; }

    Component { id: editorComponent; UI.CurveEditor { width: 420; height: 220 } }

    // Something to focus before and after the editor.
    Component {
        id: formComponent
        Column {
            Item { objectName: "before"; width: 10; height: 10; activeFocusOnTab: true }
            UI.CurveEditor { objectName: "editor"; width: 420; height: 180; points: [[40, 0], [85, 100]] }
            Item { objectName: "after"; width: 10; height: 10; activeFocusOnTab: true }
        }
    }

    TestCase {
        name: "CurveEditor"
        when: windowShown

        function focusedForm() {
            var form = createTemporaryObject(formComponent, root);
            waitForRendering(form);
            findChild(form, "editor").forceActiveFocus();
            return form;
        }

        // Tab walks the points, then leaves; it was trapped.
        function test_tabLeavesAfterLastPoint() {
            var form = focusedForm();
            var editor = findChild(form, "editor");
            keyClick(Qt.Key_Tab);
            compare(editor.selectedIndex, 1);
            verify(editor.activeFocus);
            keyClick(Qt.Key_Tab);
            verify(findChild(form, "after").activeFocus);

            editor.forceActiveFocus();
            keyClick(Qt.Key_Tab);
            verify(editor.activeFocus, "the second visit starts at the first point");
        }

        function test_backtabLeavesBeforeFirstPoint() {
            var form = focusedForm();
            var editor = findChild(form, "editor");
            editor.selectedIndex = 1;
            keyClick(Qt.Key_Backtab, Qt.ShiftModifier);
            compare(editor.selectedIndex, 0);
            verify(editor.activeFocus);
            keyClick(Qt.Key_Backtab, Qt.ShiftModifier);
            verify(findChild(form, "before").activeFocus);
        }

        readonly property real captionWidth: 40

        function test_captionAvoidsNearbyHandle() {
            var editor = createTemporaryObject(editorComponent, root, { points: [[40, 0], [60, 40], [85, 100]] });
            var cx = editor.tempToX(58);
            var cy = editor.dutyToY(CurveMath.dutyAt(58, editor.points));

            var x = editor.captionX(cx, cy, captionWidth);
            verify(!editor.captionHitsPoint(x, cy - editor.captionHeight, captionWidth), "caption at " + x + " covered by a handle");
            verify(x < cx, "caption moved left of the guide");
        }

        function test_captionStaysRightWhenClear() {
            var editor = createTemporaryObject(editorComponent, root, { points: [[40, 0], [85, 100]] });
            var cx = editor.tempToX(58);
            var cy = editor.dutyToY(CurveMath.dutyAt(58, editor.points));

            verify(editor.captionX(cx, cy, captionWidth) > cx);
        }
    }
}
