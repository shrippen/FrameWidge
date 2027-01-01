import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Effects
import QtQuick.Window
import org.kde.kirigami as Kirigami
import "."

/**
 * One line that runs to and fro where it does not fit its place (from klang): a song, a file
 * name, a path. It is soft at an edge the text goes past. Its beginning is shown first, also of
 * a name written right to left; a line break counts as a space.
 *
 *   |The name of a long so░|  waits ─▶ runs to its end ─▶ waits ─▶ runs back
 *
 *   KanteRunningText { Layout.fillWidth: true; text: song.title; font: KanteStyle.headingFont(18) }
 *
 * It stands where the text fits, out of sight, under the pointer or a finger and in a hidden
 * window. Without motion (`KanteStyle.motion`, or the platform's animations off) it is cut with
 * "…" and the tooltip has it whole. Standing or waiting it draws nothing.
 *   text, font, color   as a Text; shown as it is, never as HTML
 *   inSight             false where a page has scrolled it away
 *   allowed             false while another line runs: two at once are restless (see `rested`)
 *   pauseMs             the wait at either end
 *   pace                ms a pixel of the way takes on average, slow at both ends
 *   rested()            back at its start after a way there and back
 *   offset, overflow    how far it is gone, and how far it can go (read only)
 *   cut, running        it does not fit; it is under way (read only)
 * The software renderer draws no effects: there the edges stay hard.
 */
Item {
    id: line

    property string text: ""
    property alias font: label.font
    property alias color: label.color
    /** False where the page has scrolled it away. */
    property bool inSight: true
    /** False while another line runs: two at once are restless. */
    property bool allowed: true
    /** How long it waits at either end. */
    property int pauseMs: KanteStyle.runPause
    /** Milliseconds a pixel of the way takes, on average: eased, slow at both ends. */
    property real pace: KanteStyle.runPace
    /** Back at its start after a way there and back. */
    signal rested()

    /** How far the text is gone to the left. */
    property real offset: 0
    readonly property real overflow: Math.max(0, Math.ceil(label.implicitWidth - width))
    readonly property bool cut: width > 0 && overflow > 0
    // Not `KanteStyle.animate`: that is false in System, where a cut name has to run too.
    readonly property bool moves: KanteStyle.motion && Kirigami.Units.longDuration > 0
    readonly property bool shown: Window.visibility !== Window.Hidden && Window.visibility !== Window.Minimized
    readonly property bool running: cut && moves && allowed && inSight && visible && shown
    readonly property bool touched: pointer.hovered || finger.active
    readonly property bool elided: cut && !moves
    // A line break would make two lines of it.
    readonly property string _line: text.replace(/\s*[\r\n\u2028\u2029]+\s*/g, " ")
    // Written right to left (Hebrew, Arabic): it begins at the right, and the way goes there.
    readonly property bool _rtl: label.effectiveHorizontalAlignment === Text.AlignRight
    // How much of the text is hidden past either edge.
    readonly property real _before: _rtl ? overflow - offset : offset
    readonly property real _after: overflow - _before
    /** The whole text is told: it is cut and will not run. */
    readonly property bool hint: elided && pointer.hovered

    implicitWidth: label.implicitWidth
    implicitHeight: label.implicitHeight
    Accessible.role: Accessible.StaticText
    Accessible.name: text
    QQC2.ToolTip.text: KanteStyle.tipText(text)
    QQC2.ToolTip.visible: hint

    // Back to the start; from there it goes once nothing holds it.
    function rewind() {
        way.stop()
        offset = 0
        go()
    }
    // Under the pointer or a finger it is not even started: a `paused` set before `start()`
    // did not hold it.
    function go() {
        if (running && !touched) {
            way.start()
        }
    }
    onTouchedChanged: {
        if (!way.running) {
            go()
            return
        }
        way.paused = touched
    }
    onRunningChanged: rewind()
    onOverflowChanged: rewind()
    onTextChanged: rewind()
    Component.onCompleted: rewind()

    HoverHandler { id: pointer }
    PointHandler { id: finger }

    SequentialAnimation {
        id: way
        // One way there and back, then anew: an endless loop went on after a `stop()` from
        // within it, once it had been started anew while running.
        onFinished: {
            line.rested()
            line.rewind()
        }
        PauseAnimation { duration: line.pauseMs }
        NumberAnimation {
            target: line
            property: "offset"
            from: 0
            to: line.overflow
            duration: line.overflow * line.pace
            easing.type: Easing.InOutSine
        }
        PauseAnimation { duration: line.pauseMs }
        NumberAnimation {
            target: line
            property: "offset"
            to: 0
            duration: line.overflow * line.pace
            easing.type: Easing.InOutSine
        }
    }

    // The software renderer draws no effects: there the edge stays hard.
    readonly property bool soft: cut && !elided && GraphicsInfo.api !== GraphicsInfo.Software
    readonly property real fade: Math.min(KanteStyle.unit(24), width / 4)

    Item {
        anchors.fill: parent
        clip: line.overflow > 0
        layer.enabled: line.soft
        layer.effect: MultiEffect {
            maskEnabled: true
            maskSource: edges
            maskThresholdMin: 0.5
            maskSpreadAtMin: 1
        }

        KanteText {
            id: label
            objectName: "runningLabel"
            color: KanteStyle.textColor
            font: KanteStyle.defaultFont
            x: line._rtl ? line.width - width + line.offset : -line.offset
            width: line.elided ? line.width : implicitWidth
            height: line.height
            text: line._line
            elide: line.elided ? Text.ElideRight : Text.ElideNone
            Accessible.ignored: true
        }
    }

    // The mask: opaque, fading out at an edge the text goes past. Comes in over the first
    // pixels of the way, so nothing flicks.
    Rectangle {
        id: edges
        anchors.fill: parent
        visible: false
        layer.enabled: line.soft
        readonly property real share: line.width > 0 ? line.fade / line.width : 0
        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0
                color: Qt.rgba(1, 1, 1, line.fade > 0 ? 1 - Math.min(1, line._before / line.fade) : 1)
            }
            GradientStop { position: edges.share; color: "white" }
            GradientStop { position: 1 - edges.share; color: "white" }
            GradientStop {
                position: 1
                color: Qt.rgba(1, 1, 1, line.fade > 0 ? 1 - Math.min(1, line._after / line.fade) : 1)
            }
        }
    }
}
