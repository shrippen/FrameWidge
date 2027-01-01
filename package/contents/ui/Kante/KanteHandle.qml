import QtQuick
import "."

/**
 * Drag handle (Kante 1.88, for Klecks): the small square that shows where to grab a corner or a
 * point, over a picture or a chart. Shows only: it takes no mouse, key or touch, the app puts its
 * own handlers in it or beside it. Place its middle on the point:
 *
 *   KanteHandle { x: point.x - width / 2; y: point.y - height / 2; selected: current }
 *
 *   ┏━━┓ card ground, text-coloured edge     ┏━━┓ selected: ground and edge swap light and
 *   ┗━━┛                                     ┗━━┛ dark, the edge in the focus colour
 *
 * Its fill is no data colour, so it does not read as a value of the chart below. Smaller than
 * three edges (6 px) it would be a blot without a fill and is not drawn.
 */
Item {
    id: handle

    property real size: KanteStyle.unit(14)
    property bool selected: false
    /** Fill while not selected. Opaque, so the square stands out from any picture. */
    property color ground: Qt.tint(KanteStyle.backgroundColor, KanteStyle.cardColor)

    readonly property int _edge: 2

    implicitWidth: size
    implicitHeight: size

    Rectangle {
        objectName: "handleSquare"
        anchors.fill: parent
        visible: Math.min(width, height) >= 3 * handle._edge
        color: handle.selected ? KanteStyle.strongTextColor : handle.ground
        border.width: handle._edge
        border.color: handle.selected ? KanteStyle.focusColor : KanteStyle.strongTextColor
    }
}
