import QtQuick
import qs.services

// A line and area graph of a value history. NaN values break the line.
Canvas {
    id: root

    property var values: []
    property real maxValue: 100 // 0 = from the data
    property real minValue: 0
    property color lineColor: Colours.palette.m3primary
    property bool fill: true
    property real fillOpacity: 0.22
    property real lineWidth: 1.5
    // The x axis keeps this many samples, so the graph does not stretch while it fills.
    property int capacity: HwPulse.histLen
    property bool grid: false

    // A second series (e.g. temperature) on its own scale, dashed.
    property var values2: []
    property color color2: Colours.palette.m3tertiary
    property real maxValue2: 100
    property real minValue2: 0

    function seriesMax(v: var, fallback: real): real {
        let m = 0;
        for (const x of v)
            if (!isNaN(x) && x > m)
                m = x;
        return m > 0 ? m * 1.15 : fallback;
    }

    function drawSeries(ctx: var, v: var, lo: real, hi: real, col: color, doFill: bool, dashed: bool): void {
        if (!v || v.length === 0)
            return;
        const w = width, h = height - 1;
        const step = w / Math.max(1, capacity - 1);
        const x0 = w - (v.length - 1) * step;
        const span = Math.max(1e-6, hi - lo);
        const yOf = val => h - Math.min(1, Math.max(0, (val - lo) / span)) * (h - lineWidth) - lineWidth / 2 + 1;

        // Runs of consecutive valid samples.
        const segs = [];
        let cur = [];
        for (let i = 0; i < v.length; i++) {
            if (isNaN(v[i])) {
                if (cur.length)
                    segs.push(cur);
                cur = [];
            } else {
                cur.push([x0 + i * step, yOf(v[i])]);
            }
        }
        if (cur.length)
            segs.push(cur);

        ctx.strokeStyle = col;
        ctx.lineWidth = lineWidth;
        ctx.lineJoin = "round";
        ctx.setLineDash(dashed ? [3, 3] : []);
        for (const p of segs) {
            if (doFill && p.length > 1) {
                const g = ctx.createLinearGradient(0, 0, 0, h);
                g.addColorStop(0, Qt.rgba(col.r, col.g, col.b, fillOpacity));
                g.addColorStop(1, Qt.rgba(col.r, col.g, col.b, 0));
                ctx.fillStyle = g;
                ctx.beginPath();
                ctx.moveTo(p[0][0], h + 1);
                for (const pt of p)
                    ctx.lineTo(pt[0], pt[1]);
                ctx.lineTo(p[p.length - 1][0], h + 1);
                ctx.closePath();
                ctx.fill();
            }
            ctx.beginPath();
            ctx.moveTo(p[0][0], p[0][1]);
            for (let j = 1; j < p.length; j++)
                ctx.lineTo(p[j][0], p[j][1]);
            ctx.stroke();
        }
        ctx.setLineDash([]);
    }

    onValuesChanged: requestPaint()
    onValues2Changed: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()
    onLineColorChanged: requestPaint()

    onPaint: {
        const ctx = getContext("2d");
        ctx.reset();
        if (grid) {
            const t = Colours.palette.m3onSurface;
            ctx.strokeStyle = Qt.rgba(t.r, t.g, t.b, 0.08);
            ctx.lineWidth = 1;
            for (let q = 1; q < 4; q++) {
                const y = Math.round(height * q / 4) + 0.5;
                ctx.beginPath();
                ctx.moveTo(0, y);
                ctx.lineTo(width, y);
                ctx.stroke();
            }
        }
        drawSeries(ctx, values, minValue, maxValue > 0 ? maxValue : seriesMax(values, 1), lineColor, fill, false);
        if (values2 && values2.length)
            drawSeries(ctx, values2, minValue2, maxValue2 > 0 ? maxValue2 : seriesMax(values2, 1), color2, false, true);
    }
}
