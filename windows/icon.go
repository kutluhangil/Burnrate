package main

import (
	"bytes"
	"image"
	"image/color"
	"image/png"
	"math"
)

// Tray characters, a port of the macOS MenuBarSprites and the Linux cairo sprites. Each draws in
// an 18 x 18 unit box centred in a 22-unit square, y up. `phase` runs 0..1 per walk cycle and
// `hop` 0..1 during the finished-turn jump.

type rgb struct{ r, g, b float64 }

var (
	inkLight = rgb{0.965, 0.961, 0.957} // for the dark taskbar
	inkDark  = rgb{0.12, 0.11, 0.11}    // for the light taskbar
)

func providerColor(id string) rgb {
	switch id {
	case "claude":
		return rgb{0.851, 0.467, 0.341}
	case "codex":
		return rgb{0.478, 0.549, 1.0}
	case "antigravity":
		return rgb{0.373, 0.749, 0.478}
	case "gemini":
		return rgb{0.42, 0.66, 1.0}
	}
	return rgb{1.0, 0.62, 0.30}
}

// canvas accumulates shapes with 4 x 4 supersampling, in sprite units.
type canvas struct {
	size int
	img  *image.NRGBA
}

func newCanvas(size int) *canvas {
	return &canvas{size: size, img: image.NewNRGBA(image.Rect(0, 0, size, size))}
}

// fill paints the points where inside(x, y) is true, over what is already there.
func (c *canvas) fill(inside func(x, y float64) bool, col rgb, alpha float64) {
	const n = 4
	scale := 22.0 / float64(c.size)
	for py := 0; py < c.size; py++ {
		for px := 0; px < c.size; px++ {
			hits := 0
			for sy := 0; sy < n; sy++ {
				for sx := 0; sx < n; sx++ {
					x := (float64(px)+(float64(sx)+0.5)/n)*scale - 2
					y := 20 - (float64(py)+(float64(sy)+0.5)/n)*scale
					if inside(x, y) {
						hits++
					}
				}
			}
			if hits == 0 {
				continue
			}
			a := alpha * float64(hits) / (n * n)
			old := c.img.NRGBAAt(px, py)
			oa := float64(old.A) / 255
			na := a + oa*(1-a)
			mix := func(src float64, dst uint8) uint8 {
				return uint8(math.Round((src*a + float64(dst)/255*oa*(1-a)) / na * 255))
			}
			c.img.SetNRGBA(px, py, color.NRGBA{mix(col.r, old.R), mix(col.g, old.G), mix(col.b, old.B), uint8(math.Round(na * 255))})
		}
	}
}

func rect(x0, y0, w, h float64) func(x, y float64) bool {
	return func(x, y float64) bool { return x >= x0 && x < x0+w && y >= y0 && y < y0+h }
}

func disc(cx, cy, r float64) func(x, y float64) bool {
	return func(x, y float64) bool { return (x-cx)*(x-cx)+(y-cy)*(y-cy) <= r*r }
}

func ring(cx, cy, r, width float64) func(x, y float64) bool {
	return func(x, y float64) bool {
		d := math.Hypot(x-cx, y-cy)
		return math.Abs(d-r) <= width/2
	}
}

func roundRect(x0, y0, w, h, r float64) func(x, y float64) bool {
	return func(x, y float64) bool {
		if x < x0 || x > x0+w || y < y0 || y > y0+h {
			return false
		}
		cx := math.Max(x0+r, math.Min(x, x0+w-r))
		cy := math.Max(y0+r, math.Min(y, y0+h-r))
		return (x-cx)*(x-cx)+(y-cy)*(y-cy) <= r*r
	}
}

var (
	bitHead = []string{
		"......o.....",
		"......#.....",
		"...######...",
		"..#......#..",
		"..#.o..o.#..",
		"..#......#..",
		"...######...",
		"..#.====.#..",
		"..#......#..",
		"...######...",
	}
	bitLegsA = []string{"...#....#...", "..##....##.."}
	bitLegsB = []string{"....#..#....", "...##..##..."}
)

// renderIcon draws one frame as PNG.
func renderIcon(kind string, phase, hop float64, working bool, accent, ink rgb, size int) []byte {
	c := newCanvas(size)
	switch kind {
	case "orbit":
		drawOrbit(c, phase, hop, working, accent, ink)
	case "bars":
		drawBars(c, phase, hop, working, accent, ink)
	default:
		drawBit(c, phase, hop, working, accent, ink)
	}
	var b bytes.Buffer
	_ = png.Encode(&b, c.img)
	return b.Bytes()
}

func drawBit(c *canvas, phase, hop float64, working bool, accent, ink rgb) {
	const px = 1.4
	step := working && int(phase*4)%2 == 1
	bob := 0.0
	if step {
		bob = px
	}
	ox, oy := 9-px*6, math.Sin(hop*math.Pi)*4+bob*0.5
	rows := append(append([]string{}, bitHead...), bitLegsA...)
	if step {
		rows = append(append([]string{}, bitHead...), bitLegsB...)
	}
	blinkOff := working && int(phase*4) == 3
	for r, row := range rows {
		for col, ch := range row {
			if ch == '.' {
				continue
			}
			y := oy + float64(len(rows)-1-r)*px
			if r >= len(bitHead) {
				y -= bob * 0.5
			}
			shape := rect(ox+float64(col)*px, y, px, px)
			switch ch {
			case 'o':
				a := 1.0
				if r == 0 && blinkOff {
					a = 0.25
				}
				c.fill(shape, accent, a)
			case '=':
				if working {
					c.fill(shape, accent, 1)
				} else {
					c.fill(shape, ink, 0.45)
				}
			default:
				c.fill(shape, ink, 1)
			}
		}
	}
}

func drawOrbit(c *canvas, phase, hop float64, working bool, accent, ink rgb) {
	cx, cy := 9.0, 9+math.Sin(hop*math.Pi)*3
	c.fill(ring(cx, cy, 7, 1.2), ink, 0.4)
	c.fill(disc(cx, cy, 3), ink, 1)
	angle := 0.125 * 2 * math.Pi
	if working {
		angle = phase * 2 * math.Pi
	}
	c.fill(disc(cx+7*math.Cos(angle), cy+7*math.Sin(angle), 2.4), accent, 1)
}

func drawBars(c *canvas, phase, hop float64, working bool, accent, ink rgb) {
	lift := math.Sin(hop*math.Pi) * 3
	rest := []float64{0.45, 0.7, 0.55, 0.35}
	col := ink
	if working {
		col = accent
	}
	for i := 0; i < 4; i++ {
		level := rest[i]
		if working {
			level = 0.35 + 0.65*math.Abs(math.Sin((phase+float64(i)*0.23)*2*math.Pi))
		}
		c.fill(roundRect(1.5+float64(i)*4, 2+lift, 3, level*13, 1.2), col, 1)
	}
}
