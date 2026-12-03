/*
 * Tray character renderer matching linux/usageai_bar/tray/sprites.py and MenuBarSprites.swift.
 * Draws bit, orbit, or bars inside a 22x22 logical coordinate box.
 */
import QtQuick

Canvas {
    id: canvas

    property string kind: "bit"
    property real phase: 0.0
    property real hop: 0.0
    property bool working: false
    property color accentColor: "#D97757"
    property color inkColor: "#F6F5F4"

    readonly property var headRows: [
        "......o.....",
        "......#.....",
        "...######...",
        "..#......#..",
        "..#.o..o.#..",
        "..#......#..",
        "...######...",
        "..#.====.#..",
        "..#......#..",
        "...######..."
    ]
    readonly property var legsA: ["...#....#...", "..##....##.."]
    readonly property var legsB: ["....#..#....", "...##..##..."]

    onKindChanged: requestPaint()
    onPhaseChanged: requestPaint()
    onHopChanged: requestPaint()
    onWorkingChanged: requestPaint()
    onAccentColorChanged: requestPaint()
    onInkColorChanged: requestPaint()
    onWidthChanged: requestPaint()
    onHeightChanged: requestPaint()

    function rgbaStr(c, alpha) {
        return "rgba(" + Math.round(c.r * 255) + "," + Math.round(c.g * 255) + "," + Math.round(c.b * 255) + "," + alpha + ")"
    }

    function drawBit(ctx) {
        const px = 1.4
        const step = working && (Math.floor(phase * 4) % 2 === 1)
        const bob = step ? px : 0
        const jump = Math.sin(hop * Math.PI) * 4
        const ox = 9 - px * 6
        const oy = jump + bob * 0.5
        const rows = headRows.concat(step ? legsB : legsA)
        const blinkOff = working && (Math.floor(phase * 4) === 3)

        for (let r = 0; r < rows.length; r++) {
            const row = rows[r]
            for (let c = 0; c < row.length; c++) {
                const ch = row[c]
                if (ch === ".") continue
                const y = oy + (rows.length - 1 - r) * px - (r >= headRows.length ? bob * 0.5 : 0)
                if (ch === "o") {
                    const alpha = (r === 0 && blinkOff) ? 0.25 : 1.0
                    ctx.fillStyle = rgbaStr(accentColor, alpha)
                } else if (ch === "=") {
                    ctx.fillStyle = rgbaStr(working ? accentColor : inkColor, working ? 1.0 : 0.45)
                } else {
                    ctx.fillStyle = rgbaStr(inkColor, 1.0)
                }
                ctx.fillRect(ox + c * px, y, px, px)
            }
        }
    }

    function drawOrbit(ctx) {
        const cx = 9
        const cy = 9 + Math.sin(hop * Math.PI) * 3
        ctx.lineWidth = 1
        ctx.strokeStyle = rgbaStr(inkColor, 0.35)
        ctx.beginPath()
        ctx.arc(cx, cy, 7, 0, 2 * Math.PI)
        ctx.stroke()

        ctx.fillStyle = rgbaStr(inkColor, 1.0)
        ctx.beginPath()
        ctx.arc(cx, cy, 3, 0, 2 * Math.PI)
        ctx.fill()

        const angle = (working ? phase : 0.125) * 2 * Math.PI
        ctx.fillStyle = rgbaStr(accentColor, 1.0)
        ctx.beginPath()
        ctx.arc(cx + 7 * Math.cos(angle), cy + 7 * Math.sin(angle), 2.2, 0, 2 * Math.PI)
        ctx.fill()
    }

    function drawBars(ctx) {
        const lift = Math.sin(hop * Math.PI) * 3
        const rest = [0.45, 0.7, 0.55, 0.35]
        ctx.fillStyle = rgbaStr(working ? accentColor : inkColor, 1.0)
        for (let i = 0; i < 4; i++) {
            const t = (phase + i * 0.23) * 2 * Math.PI
            const level = working ? (0.35 + 0.65 * Math.abs(Math.sin(t))) : rest[i]
            const x = 1.5 + i * 4
            const y = 2 + lift
            const w = 3
            const h = level * 13
            const r = Math.min(1.2, h / 2)
            ctx.beginPath()
            ctx.roundedRect(x, y, w, h, r, r)
            ctx.fill()
        }
    }

    onPaint: {
        const ctx = getContext("2d")
        ctx.reset()
        ctx.clearRect(0, 0, width, height)
        const box = Math.min(width, height)
        if (box <= 0) return
        const s = box / 22.0
        ctx.save()
        ctx.translate((width - box) / 2 + 2 * s, (height - box) / 2 + 20 * s)
        ctx.scale(s, -s)
        if (kind === "orbit") {
            drawOrbit(ctx)
        } else if (kind === "bars") {
            drawBars(ctx)
        } else {
            drawBit(ctx)
        }
        ctx.restore()
    }
}
