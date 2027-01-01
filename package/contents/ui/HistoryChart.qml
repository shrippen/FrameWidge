import QtQuick
import QtQuick.Layouts
import org.kde.plasma.components as PlasmaComponents
import org.kde.kirigami as Kirigami

import "Kante"

import "js/SensorSeries.js" as SensorSeries

// Lines over time with a labelled value axis and a read-out under the pointer:
// a Canvas in the System style, KanteLineChart in the Kante styles. The time
// axis is the caller's (`plotLeft`, `plotRight` say where the lines run).
Item {
    id: chart

    property var series: ({})  // { name: [[ts_ms, value], ...] }
    property var names: []     // fixed order; the index picks the color
    property var colors: []    // System style, per name
    property var labels: ({})  // name -> shown name, in the read-out
    // Value axis: from, to, distance of the System style's grid lines.
    property real minValue: 0
    property real maxValue: 100
    property real step: 20
    property string unit: ""       // behind axis and read-out values
    property bool filled: false    // System style: area under the lines
    property string summary: ""    // for screen readers, which see no lines

    readonly property real plotLeft: KanteStyle.active ? kante.padLeft + kante.mark / 2 : canvas.padLeft
    readonly property real plotRight: KanteStyle.active ? kante.mark / 2 : canvas.padRight

    readonly property var aligned: SensorSeries.align(series, names)

    KanteLineChart {
        id: kante
        anchors.fill: parent
        visible: KanteStyle.active
        series: chart.aligned.values
        labels: chart.aligned.times.map(function(ts) { return Qt.formatTime(new Date(ts), "hh:mm:ss"); })
        minValue: chart.minValue
        maxValue: chart.maxValue
        unit: chart.unit
        axis: true
        Accessible.role: Accessible.Graphic
        Accessible.name: chart.summary
    }

    Canvas {
        id: canvas
        anchors.fill: parent
        visible: !KanteStyle.active
        Accessible.role: Accessible.Graphic
        Accessible.name: chart.summary

        readonly property int padLeft: 40
        readonly property int padRight: 12
        readonly property int padTop: 8
        readonly property int padBottom: 8

        // Set by the MouseArea below; -1 means "not hovering".
        property real hoverX: -1
        property var hoverEntries: [] // [{ name, value, color }]

        // Time range of all lines, null without data.
        function range() {
            var from = Infinity, to = -Infinity;
            for (var name in chart.series) {
                var points = chart.series[name];
                if (points.length === 0) continue;
                from = Math.min(from, points[0][0]);
                to = Math.max(to, points[points.length - 1][0]);
            }
            if (from === Infinity) return null;
            return { from: from, to: Math.max(to, from + 1) };
        }

        function xPx(t, r) { return padLeft + (t - r.from) / (r.to - r.from) * (width - padLeft - padRight); }
        function yPx(v) { return padTop + (1 - (v - chart.minValue) / (chart.maxValue - chart.minValue)) * (height - padTop - padBottom); }

        function drawGrid(ctx) {
            ctx.strokeStyle = Kirigami.Theme.disabledTextColor;
            ctx.fillStyle = Kirigami.Theme.textColor;
            ctx.lineWidth = 0.5;
            ctx.font = "10px sans-serif";
            ctx.textAlign = "right";
            for (var v = chart.minValue; v <= chart.maxValue + chart.step / 2; v += chart.step) {
                var y = yPx(v);
                ctx.beginPath(); ctx.moveTo(padLeft, y); ctx.lineTo(width - padRight, y); ctx.stroke();
                ctx.fillText(Math.round(v) + chart.unit, padLeft - 4, y + 4);
            }
        }

        function trace(ctx, points, r) {
            ctx.beginPath();
            ctx.moveTo(xPx(points[0][0], r), yPx(points[0][1]));
            for (var i = 1; i < points.length; i++) {
                ctx.lineTo(xPx(points[i][0], r), yPx(points[i][1]));
            }
        }

        function drawLine(ctx, points, color, r) {
            if (chart.filled) {
                trace(ctx, points, r);
                ctx.lineTo(xPx(points[points.length - 1][0], r), yPx(chart.minValue));
                ctx.lineTo(xPx(points[0][0], r), yPx(chart.minValue));
                ctx.closePath();
                ctx.fillStyle = color;
                ctx.globalAlpha = 0.3;
                ctx.fill();
                ctx.globalAlpha = 1;
            }

            trace(ctx, points, r);
            ctx.strokeStyle = color;
            ctx.lineWidth = 2;
            ctx.lineJoin = "round";
            ctx.stroke();
        }

        // Crosshair and the nearest point of each line.
        function drawHover(ctx, r) {
            if (hoverX < padLeft || hoverX > width - padRight) return [];

            var time = r.from + (hoverX - padLeft) / (width - padLeft - padRight) * (r.to - r.from);
            var entries = [];
            for (var i = 0; i < chart.names.length; i++) {
                var points = chart.series[chart.names[i]];
                if (!points || points.length === 0) continue;
                var point = SensorSeries.nearest(points, time);
                entries.push({ name: chart.names[i], value: point[1], color: chart.colors[i] });

                ctx.fillStyle = chart.colors[i];
                ctx.beginPath();
                ctx.arc(xPx(point[0], r), yPx(point[1]), 3, 0, 2 * Math.PI);
                ctx.fill();
            }

            ctx.strokeStyle = Kirigami.Theme.textColor;
            ctx.globalAlpha = 0.3;
            ctx.lineWidth = 1;
            ctx.beginPath();
            ctx.moveTo(hoverX, padTop);
            ctx.lineTo(hoverX, height - padBottom);
            ctx.stroke();
            ctx.globalAlpha = 1;
            return entries;
        }

        onPaint: {
            var ctx = getContext("2d");
            ctx.clearRect(0, 0, width, height);
            var r = range();
            if (!r) {
                hoverEntries = [];
                return;
            }

            drawGrid(ctx);
            for (var i = 0; i < chart.names.length; i++) {
                var points = chart.series[chart.names[i]];
                if (points && points.length > 0) drawLine(ctx, points, chart.colors[i], r);
            }
            hoverEntries = drawHover(ctx, r);
        }

        onWidthChanged: requestPaint()
        onHeightChanged: requestPaint()
        onHoverXChanged: requestPaint()

        MouseArea {
            anchors.fill: parent
            hoverEnabled: true
            onPositionChanged: function(mouse) { canvas.hoverX = mouse.x; }
            onExited: canvas.hoverX = -1
        }
    }

    onSeriesChanged: canvas.requestPaint()
    onColorsChanged: canvas.requestPaint()
    onMinValueChanged: canvas.requestPaint()
    onMaxValueChanged: canvas.requestPaint()

    // Read-out following the crosshair; may reach past a low chart.
    Rectangle {
        visible: !KanteStyle.active && canvas.hoverEntries.length > 0
        z: 1
        x: Math.min(Math.max(canvas.hoverX + Kirigami.Units.smallSpacing, 0), parent.width - width)
        y: Math.min(Kirigami.Units.smallSpacing, parent.height - height)
        width: readout.implicitWidth + Kirigami.Units.largeSpacing
        height: readout.implicitHeight + Kirigami.Units.smallSpacing
        color: Kirigami.Theme.backgroundColor
        opacity: 0.9
        radius: Kirigami.Units.cornerRadius
        border.color: Kirigami.Theme.disabledTextColor
        border.width: 1

        ColumnLayout {
            id: readout
            anchors.centerIn: parent
            spacing: 0

            Repeater {
                model: canvas.hoverEntries
                RowLayout {
                    required property var modelData
                    spacing: Kirigami.Units.smallSpacing / 2
                    Rectangle {
                        Layout.preferredWidth: Kirigami.Units.smallSpacing * 2
                        Layout.preferredHeight: width
                        radius: width / 2
                        color: modelData.color
                        Accessible.ignored: true // decorative; the label names the line
                    }
                    PlasmaComponents.Label {
                        text: (chart.labels[modelData.name] || modelData.name) + ": " + Math.round(modelData.value) + chart.unit
                        font.pointSize: Kirigami.Theme.smallFont.pointSize
                    }
                }
            }
        }
    }
}
