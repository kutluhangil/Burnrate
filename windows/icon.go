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

func segment(x1, y1, x2, y2, width float64) func(x, y float64) bool {
	dx, dy := x2-x1, y2-y1
	len2 := dx*dx + dy*dy
	r := width / 2
	return func(x, y float64) bool {
		if len2 == 0 {
			return (x-x1)*(x-x1)+(y-y1)*(y-y1) <= r*r
		}
		t := ((x-x1)*dx + (y-y1)*dy) / len2
		if t < 0 {
			t = 0
		} else if t > 1 {
			t = 1
		}
		px, py := x1+t*dx, y1+t*dy
		return (x-px)*(x-px)+(y-py)*(y-py) <= r*r
	}
}

func poly(pts [][2]float64) func(x, y float64) bool {
	return func(x, y float64) bool {
		inside := false
		j := len(pts) - 1
		for i := range pts {
			xi, yi := pts[i][0], pts[i][1]
			xj, yj := pts[j][0], pts[j][1]
			if (yi > y) != (yj > y) && x < (xj-xi)*(y-yi)/(yj-yi)+xi {
				inside = !inside
			}
			j = i
		}
		return inside
	}
}

func star4Shape(cx, cy, radius, inner, angle float64) func(x, y float64) bool {
	pts := make([][2]float64, 8)
	for i := 0; i < 8; i++ {
		rad := angle + float64(i)*math.Pi/4
		l := inner
		if i%2 == 0 {
			l = radius
		}
		pts[i] = [2]float64{cx + l*math.Cos(rad), cy + l*math.Sin(rad)}
	}
	return poly(pts)
}

func ellipseRing(cx, cy, rx, ry, width, angle float64) func(x, y float64) bool {
	cosA, sinA := math.Cos(angle), math.Sin(angle)
	half := width / 2
	return func(x, y float64) bool {
		dx, dy := x-cx, y-cy
		lx := dx*cosA + dy*sinA
		ly := -dx*sinA + dy*cosA
		q := math.Hypot(lx/rx, ly/ry)
		if q == 0 {
			return false
		}
		// Approximate normal distance to ellipse boundary.
		gx := lx / (rx * rx)
		gy := ly / (ry * ry)
		grad := math.Hypot(gx, gy)
		if grad == 0 {
			return false
		}
		dist := math.Abs((q*q-1)/2) / grad
		return dist <= half
	}
}

// resolveCharacter maps "auto" to the active provider's signature animation.
func resolveCharacter(kind, provider string) string {
	if kind != "auto" {
		return kind
	}
	switch provider {
	case "claude":
		return "unicode"
	case "codex":
		return "helix"
	case "antigravity":
		return "levitate"
	case "gemini":
		return "spark"
	default:
		return "unicode"
	}
}

var unicodeFrames = []int{0, 1, 2, 3, 4, 5, 4, 3, 2, 1}

// renderIcon draws one frame as PNG.
func renderIcon(kind string, phase, hop float64, working bool, accent, ink rgb, size int) []byte {
	c := newCanvas(size)
	switch resolveCharacter(kind, "claude") {
	case "unicode":
		drawUnicode(c, phase, hop, working, accent, ink)
	case "helix":
		drawHelix(c, phase, hop, working, accent, ink)
	case "levitate":
		drawLevitate(c, phase, hop, working, accent, ink)
	case "spark":
		drawSpark(c, phase, hop, working, accent, ink)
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

func drawUnicode(c *canvas, phase, hop float64, working bool, accent, ink rgb) {
	col := ink
	if working {
		col = accent
	}
	cx, cy := 9.0, 9.0+math.Sin(hop*math.Pi)*3
	idx := int(phase * float64(len(unicodeFrames)))
	if idx < 0 {
		idx = 0
	} else if idx >= len(unicodeFrames) {
		idx = len(unicodeFrames) - 1
	}
	step := 3
	if hop > 0.1 {
		step = 5
	} else if working {
		step = unicodeFrames[idx]
	}
	rot := 0.0
	if working {
		rot = phase * (math.Pi / 3)
	}
	if step == 0 {
		c.fill(disc(cx, cy, 1.8), col, 1)
		return
	}
	specs := []struct {
		count  int
		length float64
		altLen float64
		width  float64
		core   float64
	}{
		{0, 0, 0, 0, 1.8},
		{4, 4.6, 4.6, 1.5, 0},
		{6, 6.0, 6.0, 1.35, 0},
		{8, 6.8, 4.8, 1.3, 0},
		{8, 7.2, 7.2, 1.65, 1.8},
		{12, 7.6, 6.0, 1.3, 2.0},
	}
	sp := specs[step]
	for i := 0; i < sp.count; i++ {
		angle := rot + float64(i)*(2*math.Pi/float64(sp.count))
		r := sp.length
		if i%2 == 1 {
			r = sp.altLen
		}
		c.fill(segment(cx, cy, cx+r*math.Cos(angle), cy+r*math.Sin(angle), sp.width), col, 1)
	}
	if sp.core > 0 {
		c.fill(disc(cx, cy, sp.core), col, 1)
	}
}

func drawHelix(c *canvas, phase, hop float64, working bool, accent, ink rgb) {
	cx, cy := 9.0, 9.0+math.Sin(hop*math.Pi)*3
	spin := 0.0
	if working {
		spin = phase * 2 * math.Pi
	}
	rx, ry := 7.0, 3.3
	ringAlpha := 0.75
	if working {
		ringAlpha = 0.45
	}
	for _, tilt := range []float64{math.Pi / 6, -math.Pi / 6} {
		c.fill(ellipseRing(cx, cy, rx, ry, 1.15, tilt+spin*0.25), ink, ringAlpha)
	}
	c.fill(disc(cx, cy, 1.7), ink, 1)
	nodeCol := ink
	if working {
		nodeCol = accent
	}
	for idx, tilt := range []float64{math.Pi / 6, -math.Pi / 6} {
		t := 0.125 * 2 * math.Pi
		if working {
			t = phase * 2 * math.Pi
		}
		if idx == 1 {
			t += math.Pi
		}
		a := tilt + spin*0.25
		px, py := rx*math.Cos(t), ry*math.Sin(t)
		nx := cx + px*math.Cos(a) - py*math.Sin(a)
		ny := cy + px*math.Sin(a) + py*math.Cos(a)
		c.fill(disc(nx, ny, 2.0), nodeCol, 1)
	}
}

func drawLevitate(c *canvas, phase, hop float64, working bool, accent, ink rgb) {
	jump := math.Sin(hop*math.Pi) * 3
	floatY := 0.0
	if working {
		floatY = math.Sin(phase*2*math.Pi) * 1.8
	}
	c.fill(ellipseRing(9.0, 3.4, 6.0, 1.6, 1.2, 0), ink, 0.45)
	cy := 10.4 + floatY + jump
	col := ink
	if working {
		col = accent
	}
	c.fill(poly([][2]float64{
		{9.0, cy + 5.6},
		{13.8, cy - 0.8},
		{9.0, cy - 3.6},
		{4.2, cy - 0.8},
	}), col, 1)
	if working {
		for _, item := range []struct{ dx, off float64 }{{-5.8, 0}, {5.8, 0.5}} {
			p := math.Mod(phase+item.off, 1)
			py := 3.2 + p*11.5
			c.fill(disc(9.0+item.dx, py, 1.1), accent, (1-p)*0.9)
		}
	}
}

func drawSpark(c *canvas, phase, hop float64, working bool, accent, ink rgb) {
	cx, cy := 9.0, 9.0+math.Sin(hop*math.Pi)*3
	pulse := 0.85
	tilt := 0.0
	col := ink
	if working {
		pulse = 0.72 + 0.28*math.Abs(math.Sin(phase*math.Pi))
		tilt = math.Sin(phase*2*math.Pi) * 0.22
		col = accent
	}
	c.fill(star4Shape(cx, cy, 7.4*pulse, 2.1*pulse, tilt), col, 1)
	if working {
		a1 := 0.25 + 0.75*math.Abs(math.Sin(phase*2*math.Pi))
		a2 := 0.25 + 0.75*math.Abs(math.Cos(phase*2*math.Pi))
		c.fill(star4Shape(cx+5.2, cy+5.2, 2.3, 0.7, 0), accent, a1)
		c.fill(star4Shape(cx-5.2, cy-5.2, 2.0, 0.6, 0), accent, a2)
	}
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
