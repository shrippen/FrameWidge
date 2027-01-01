import QtQuick
import QtQuick.Controls as QQC2
import QtQuick.Layouts
import QtQuick.Shapes
import org.kde.kirigami as Kirigami
import "."

/**
 * Segmented control: one row, the chosen segment filled with the accent. `model` is a
 * list of labels (an empty label makes the segment icon only), `icons` an optional list of
 * icon names and `tooltips` an optional list of hints (needed for icon-only segments).
 * `disabledIndexes` (Kante 1.28) lists segments that cannot be chosen, e.g. [2]: muted and
 * struck through (not colour alone), no click, arrow keys skip them, screen readers hear
 * them as unavailable. Their tooltip still shows, so it can say why. With `enabled: false` the
 * whole control is dimmed like the other controls and takes no click or key.
 * When the segments do not fit they scroll sideways like the tabs of KanteTabBar (Kante 1.88):
 * an arrow (‹ ›) marks each side with hidden segments, a tap on it scrolls that way, and the
 * chosen segment is kept in view.
 */
FocusScope {
    id: seg

    property var model: []
    property var icons: []
    property var tooltips: []
    property var disabledIndexes: []
    property int currentIndex: 0
    /** The colour behind the control, for the side arrows (Kante 1.88), as on KanteTabBar. */
    property color edgeColor: KanteStyle.backgroundColor
    signal activated(int index)

    implicitHeight: KanteStyle.heightMedium
    implicitWidth: row.implicitWidth
    activeFocusOnTab: true

    Keys.onLeftPressed: select(nextEnabled(-1))
    Keys.onRightPressed: select(nextEnabled(1))

    /** Whether segment i is in `disabledIndexes`. */
    function isDisabled(i) {
        return !!disabledIndexes && disabledIndexes.indexOf(i) >= 0
    }
    // The next segment in direction dir (-1 left, 1 right) that is not disabled; else the current.
    function nextEnabled(dir) {
        for (let i = currentIndex + dir; i >= 0 && i < model.length; i += dir) {
            if (!isDisabled(i)) {
                return i
            }
        }
        return currentIndex
    }

    function select(i) {
        if (isDisabled(i)) {
            return
        }
        if (i !== currentIndex) {
            currentIndex = i
            activated(i)
        }
    }

    // Brings the chosen segment into view; once the segments exist.
    function _showCurrent(motion) {
        const item = rep.count > 0 ? rep.itemAt(currentIndex) : null
        if (item) {
            side.show(item, motion)
        }
    }
    onCurrentIndexChanged: _showCurrent(KanteSideScroll.Motion.Slide)

    // Dimmed when disabled, on the parts (like the other controls): `opacity` stays the app's.
    KanteCard.Box {
        id: frame
        anchors.fill: parent
        opacity: seg.enabled ? 1 : 0.5
        fill: KanteStyle.sunkenColor
        lineWidth: 1
        line: seg.activeFocus ? KanteStyle.focusColor : KanteStyle.frameColor
    }

    KanteSideScroll {
        id: side
        // The row is as wide as the control, 2 px more than the frame's inside: that still fits.
        readonly property bool needed: row.implicitWidth > seg.width + 1
        anchors.fill: parent
        anchors.margins: 1
        // Arrows and cut-off fills stay between the stairs of a stepped frame.
        anchors.leftMargin: 1 + (needed ? frame.reach : 0)
        anchors.rightMargin: anchors.leftMargin
        contentWidth: needed ? row.implicitWidth : width
        clipped: needed
        // The frame's fill lets the ground through; the arrows need it opaque, or the words show too.
        edgeColor: Qt.tint(seg.edgeColor, Qt.alpha(frame.fill, frame.fill.a * frame.opacity))
        onWidthChanged: seg._showCurrent(KanteSideScroll.Motion.Jump)
        onContentWidthChanged: seg._showCurrent(KanteSideScroll.Motion.Jump)

        Row {
            id: row
            width: side.contentWidth
            height: side.height
            opacity: seg.enabled ? 1 : 0.5

            Repeater {
                id: rep
                model: seg.model
                delegate: Rectangle {
                    id: item
                    required property int index
                    required property var modelData
                    readonly property bool current: seg.currentIndex === index
                    readonly property bool off: seg.isDisabled(index)
                    readonly property string iconName: seg.icons && seg.icons.length > index ? String(seg.icons[index]) : ""
                    readonly property string tip: seg.tooltips && seg.tooltips.length > index ? String(seg.tooltips[index]) : ""
                    readonly property color ink: current ? KanteStyle.accentForegroundColor
                        : (off ? KanteStyle.disabledTextColor : (hover.hovered ? KanteStyle.strongTextColor : KanteStyle.mutedTextColor))
                    width: content.implicitWidth + KanteStyle.unit(String(modelData).length === 0 ? 20 : 28)
                    height: parent.height
                    property color fill: current ? KanteStyle.accentColor : (hover.hovered && !off ? KanteStyle.cardColor : "transparent")
                    color: frame.stepped ? "transparent" : fill
                    Behavior on fill { ColorAnimation { duration: KanteStyle.durationFast } }

                    // Stepped: this segment's part of the frame's inside, so an end fill follows the stairs.
                    // `shade.parent`, not `item`: in a Loader that name is the loaded item.
                    Loader {
                        id: shade
                        // Not out of view: the software renderer paints a Shape there too.
                        active: frame.stepped && shade.parent.x + shade.parent.width > side.contentX
                            && shade.parent.x < side.contentX + side.width + 2
                        sourceComponent: Shape {
                            antialiasing: false
                            layer.enabled: visible && GraphicsInfo.api === GraphicsInfo.Software
                            ShapePath {
                                fillColor: shade.parent.fill
                                strokeWidth: -1
                                PathPolyline {
                                    path: KanteOutline.slice(seg.width, seg.height, 1, KanteStyle.chamferSmall,
                                                             side.x - 1 + shade.parent.x - side.contentX, shade.parent.width)
                                }
                            }
                        }
                    }

                    RowLayout {
                        id: content
                        anchors.centerIn: parent
                        opacity: item.off ? 0.6 : 1
                        spacing: KanteStyle.unit(6)
                        KanteIcon {
                            visible: item.iconName.length > 0
                            Layout.preferredWidth: Kirigami.Units.iconSizes.small
                            Layout.preferredHeight: Kirigami.Units.iconSizes.small
                            iconSource: item.iconName
                            color: item.ink
                        }
                        KanteText {
                            visible: String(item.modelData).length > 0
                            text: KanteStyle.caps(item.modelData, font)
                            Accessible.name: item.modelData
                            font: KanteStyle.labelFont()
                            color: item.ink
                        }
                    }
                    // Disabled: a line through label and icon, so it does not rely on colour.
                    Rectangle {
                        visible: item.off
                        anchors.centerIn: content
                        width: content.width + KanteStyle.unit(6)
                        height: Math.max(1, KanteStyle.unit(1.5))
                        color: item.ink
                        opacity: content.opacity
                    }
                    HoverHandler { id: hover }
                    QQC2.ToolTip.text: KanteStyle.tipText(item.tip)
                    QQC2.ToolTip.visible: hover.hovered && item.tip.length > 0
                    QQC2.ToolTip.delay: 500
                    // Click and accessibility on a child: a disabled item reports the disabled
                    // state and takes no taps, while the hover (tooltip) above stays alive.
                    Item {
                        anchors.fill: parent
                        enabled: !item.off
                        TapHandler { onTapped: seg.select(item.index) }
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: String(item.modelData).length > 0 ? item.modelData : item.tip
                        Accessible.checked: item.current
                        // Screen readers pick a segment through these, not through a tap; Qt sends
                        // them to a disabled control too (review #174).
                        Accessible.onPressAction: if (seg.enabled) { seg.select(item.index) }
                        Accessible.onToggleAction: if (seg.enabled) { seg.select(item.index) }
                    }
                }
            }
        }
    }
}
