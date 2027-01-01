import QtQuick
import "."

/**
 * A row that scrolls sideways when it needs more room than it has: what KanteTabBar and
 * KanteSegmented share. An arrow (‹ ›) over a fade into `edgeColor` marks each side with
 * hidden items, and a tap on it scrolls that way. `show(item)` brings an item of the row into
 * view, clear of the arrows. Not for apps.
 *
 *   ┌──────────────────────────┐
 *   │ ‹ ░rte   Fehler   Abde░ ›│
 *   └──────────────────────────┘
 */
Item {
    id: side

    /** How `show` gets there. */
    enum Motion {
        Slide,
        Jump
    }

    default property alias content: flick.flickableData
    /** Width of the whole row. */
    property alias contentWidth: flick.contentWidth
    property alias contentX: flick.contentX
    /** The ground the arrows fade into: the colour behind the row. */
    property color edgeColor: KanteStyle.backgroundColor
    property real edgeHeight: height
    /** Nothing shows beside the row; off where the row fits and may touch the frame around it. */
    property alias clipped: flick.clip
    /** Room an arrow takes at a side that still hides items. */
    readonly property real arrowWidth: KanteStyle.unit(40)
    /** Items hidden to the left or right. */
    readonly property bool moreBefore: flick.contentX > 1
    readonly property bool moreAfter: flick.contentX + flick.width < flick.contentWidth - 1

    /** Scrolls until `item`, a child of the row, is in view. */
    function show(item, motion) {
        // Items left of this one stay hidden while it is not the first: keep the arrow's room.
        const before = item.x > 0 ? arrowWidth : 0
        const after = item.x + item.width < flick.contentWidth - 1 ? arrowWidth : 0
        const most = Math.max(0, flick.contentWidth - flick.width)
        slide.enabled = motion !== KanteSideScroll.Motion.Jump
        if (item.x - before < scrollTarget()) {
            flick.contentX = Math.max(0, item.x - before)
        } else if (item.x + item.width + after > scrollTarget() + flick.width) {
            // An item wider than the room between the arrows keeps its start in view.
            const end = Math.min(most, item.x + item.width + after - flick.width)
            flick.contentX = Math.min(end, Math.max(0, item.x - before))
        }
        slide.enabled = true
    }

    /** Where the row scrolls to: the end of a running slide, not its current point. */
    function scrollTarget() {
        return slideMotion.running ? slide.targetValue : flick.contentX
    }

    /** Scrolls most of a width towards `direction` (-1 left, 1 right): a side arrow's tap. */
    function page(direction) {
        const most = Math.max(0, flick.contentWidth - flick.width)
        flick.contentX = Math.max(0, Math.min(most, scrollTarget() + direction * flick.width * 0.8))
    }

    // The room or the row changed: a running slide ends, or it would go on to a place that may be
    // gone. The row stands where the slide was going, within the new ends.
    function _settle() {
        const target = scrollTarget()
        const most = Math.max(0, flick.contentWidth - flick.width)
        const valid = Math.max(0, Math.min(most, target))
        if (!slideMotion.running && valid === flick.contentX) {
            return
        }

        slide.enabled = false
        flick.contentX = valid
        slide.enabled = true
    }

    // A side with hidden items: an arrow over a fade, so a label cut at the edge never passes for
    // the last one (Kontra QA 14.11.: "Taste…" at 200 %). Not a Tab stop: the arrows of the
    // keyboard keep the selection in view, clear of the arrows (`show`).
    component Edge: Item {
        id: edge
        required property int direction
        x: direction < 0 ? 0 : side.width - width
        width: side.arrowWidth
        height: side.edgeHeight
        Accessible.ignored: true
        // The sides are left and right in every language.
        LayoutMirroring.enabled: false
        LayoutMirroring.childrenInherit: true

        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: edge.direction < 0 ? side.edgeColor : "transparent" }
                GradientStop { position: 0.55; color: side.edgeColor }
                GradientStop { position: 1; color: edge.direction < 0 ? "transparent" : side.edgeColor }
            }
        }
        KanteText {
            anchors.verticalCenter: parent.verticalCenter
            anchors.left: edge.direction < 0 ? parent.left : undefined
            anchors.right: edge.direction < 0 ? undefined : parent.right
            anchors.margins: KanteStyle.unit(6)
            text: edge.direction < 0 ? "‹" : "›"
            font: KanteStyle.titleFont(KanteStyle.labelFont().pointSize * 1.4)
            opacity: side.enabled ? 1 : 0.5
            color: arrowArea.containsMouse ? KanteStyle.strongTextColor : KanteStyle.mutedTextColor
        }
        // A MouseArea, not a TapHandler: it takes the press, so the item under the fade is not
        // chosen as well.
        MouseArea {
            id: arrowArea
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: side.page(edge.direction)
        }
    }

    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: height
        flickableDirection: Flickable.HorizontalFlick
        boundsBehavior: Flickable.StopAtBounds
        interactive: contentWidth > width
        clip: true
        onWidthChanged: side._settle()
        onContentWidthChanged: side._settle()
        Behavior on contentX {
            id: slide
            NumberAnimation { id: slideMotion; duration: KanteStyle.duration; easing.type: Easing.OutCubic }
        }
    }

    Edge {
        objectName: "moreBefore"
        direction: -1
        visible: side.moreBefore
    }
    Edge {
        objectName: "moreAfter"
        direction: 1
        visible: side.moreAfter
    }
}
