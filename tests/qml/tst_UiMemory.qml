import QtQuick
import QtTest

import "../../package/contents/ui/js/UiMemory.js" as UiMemory

TestCase {
    name: "UiMemory"

    function test_minutes_onlyTheOfferedOnes() {
        compare(UiMemory.minutes(1), 1);
        compare(UiMemory.minutes(30), 30);
        compare(UiMemory.minutes(7), 5);
        compare(UiMemory.minutes(undefined), 5);
    }

    function test_tab_staysInRange() {
        compare(UiMemory.tab(3, 4), 3);
        compare(UiMemory.tab(4, 4), 0);
        compare(UiMemory.tab(-1, 4), 0);
        compare(UiMemory.tab(undefined, 4), 0);
    }

    function test_list_dropsEmptyEntries() {
        compare(UiMemory.list(["a", ""]), ["a"]);
        compare(UiMemory.list(undefined), []);
    }

    function test_toggle_addsAndRemoves() {
        var names = ["a"];
        compare(UiMemory.toggle(names, "b"), ["a", "b"]);
        compare(UiMemory.toggle(names, "a"), []);
        compare(names, ["a"], "the given list stays");
    }
}
