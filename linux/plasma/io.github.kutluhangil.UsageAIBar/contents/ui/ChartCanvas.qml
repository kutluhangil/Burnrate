/*
 * Stacked daily or monthly cost bar chart matching linux/usageai_bar/ui/chart.py.
 */
import QtQuick

Item {
    id: chartRoot

    property var bars: []
    property real maxCost: 1.0
    property int hoveredIndex: -1
    property color emptyBarColor: Qt.rgba(1, 1, 1, 0.12)

    readonly property var hoveredBar: (hoveredIndex >= 0 && hoveredIndex < bars.length) ? bars[hoveredIndex] : null

    implicitHeight: 72

    onBarsChanged: {
        hoveredIndex = -1
        canvas.requestPaint()
    }
    onMaxCostChanged: canvas.requestPaint()
    onHoveredIndexChanged: canvas.requestPaint()

    Canvas {
        id: canvas
        anchors.fill: parent

        function rgbaHex(hex, alpha) {
            const c = Qt.color(hex)
            return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + alpha + ")"
        }

        onPaint: {
            const ctx = getContext("2d")
            ctx.reset()
            ctx.clearRect(0, 0, width, height)
            const list = chartRoot.bars || []
            if (list.length === 0 || width <= 0 || height <= 0) return

            const top = chartRoot.maxCost > 0 ? chartRoot.maxCost : 1.0
            const slot = width / list.length
            const barW = Math.max(1.0, slot * 0.7)

            for (let i = 0; i < list.length; i++) {
                const bar = list[i]
                const x = i * slot + (slot - barW) / 2
                const alpha = (chartRoot.hoveredIndex < 0 || chartRoot.hoveredIndex === i) ? 1.0 : 0.45

                if (!bar.total_cost || bar.total_cost <= 0) {
                    ctx.fillStyle = chartRoot.emptyBarColor
                    ctx.fillRect(x, height - 1.5, barW, 1.5)
                    continue
                }

                let y = height
                const segs = bar.segments || []
                for (let j = 0; j < segs.length; j++) {
                    const seg = segs[j]
                    const h = (seg.cost / top) * (height - 2)
                    if (h <= 0) continue
                    ctx.fillStyle = rgbaHex(seg.color, alpha)
                    ctx.fillRect(x, y - h, barW, h)
                    y -= h
                }
            }
        }
    }

    MouseArea {
        anchors.fill: parent
        hoverEnabled: true
        onPositionChanged: mouse => {
            const list = chartRoot.bars || []
            if (list.length === 0 || width <= 0) {
                chartRoot.hoveredIndex = -1
                return
            }
            const slot = width / list.length
            const idx = Math.floor(mouse.x / slot)
            chartRoot.hoveredIndex = (idx >= 0 && idx < list.length) ? idx : -1
        }
        onExited: chartRoot.hoveredIndex = -1
    }
}
