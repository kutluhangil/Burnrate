package main

import (
	"bytes"
	"image"
	"image/color"
	"image/png"
	"math"
	"sort"
)

// Tray characters, a port of the macOS MenuBarSprites and the Linux cairo sprites. Each draws in
// an 18 x 18 unit box centred in a 22-unit square, y up. `phase` runs 0..1 per walk cycle and
// `hop` 0..1 during the finished-turn jump.

type rgb struct{ r, g, b float64 }

var (
	inkLight = rgb{0.965, 0.961, 0.957} // for the dark taskbar
	inkDark  = rgb{0.12, 0.11, 0.11}    // for the light taskbar
	rgbWhite = rgb{1, 1, 1}
	rgbBlack = rgb{0, 0, 0}
)

func mixRGB(a, b rgb, frac float64) rgb {
	if frac < 0 {
		frac = 0
	} else if frac > 1 {
		frac = 1
	}
	return rgb{a.r + (b.r-a.r)*frac, a.g + (b.g-a.g)*frac, a.b + (b.b-a.b)*frac}
}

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

func triangle(a, b, c [2]float64) func(x, y float64) bool {
	return poly([][2]float64{a, b, c})
}

func taperedRay(cx, cy, angle, length, halfW float64) func(x, y float64) bool {
	ux, uy := math.Cos(angle), math.Sin(angle)
	nx, ny := -uy, ux
	sh := length * 0.28
	return poly([][2]float64{
		{cx, cy},
		{cx + ux*sh + nx*halfW, cy + uy*sh + ny*halfW},
		{cx + ux*length, cy + uy*length},
		{cx + ux*sh - nx*halfW, cy + uy*sh - ny*halfW},
	})
}

func curvedStar4(cx, cy, radius, pinch, angle float64) func(x, y float64) bool {
	const segs = 8
	pts := make([][2]float64, 0, 4*segs)
	ctrl := radius * pinch
	for i := 0; i < 4; i++ {
		a0 := angle + float64(i)*(math.Pi/2)
		aMid := a0 + math.Pi/4
		a1 := a0 + math.Pi/2
		x0, y0 := cx+radius*math.Cos(a0), cy+radius*math.Sin(a0)
		x1, y1 := cx+radius*math.Cos(a1), cy+radius*math.Sin(a1)
		qx, qy := cx+ctrl*math.Cos(aMid), cy+ctrl*math.Sin(aMid)
		for s := 0; s < segs; s++ {
			t := float64(s) / segs
			u := 1 - t
			px := u*u*x0 + 2*u*t*qx + t*t*x1
			py := u*u*y0 + 2*u*t*qy + t*t*y1
			pts = append(pts, [2]float64{px, py})
		}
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
	cx, cy := 9.0, 9.0+math.Sin(hop*math.Pi)*2.4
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
		rot = -phase * (math.Pi / 3)
	}
	if step == 0 {
		c.fill(ring(cx, cy, 3.8, 0.7), col, 0.30)
		c.fill(disc(cx, cy, 2.0), col, 1)
		return
	}
	specs := []struct {
		count     int
		len       float64
		altLen    float64
		halfW     float64
		altHalfW  float64
		coreGleam float64
	}{
		{0, 0, 0, 0, 0, 0},
		{8, 5.6, 2.7, 1.05, 0.55, 0},
		{6, 6.6, 5.4, 0.95, 0.78, 0},
		{8, 7.4, 5.0, 0.95, 0.70, 0},
		{10, 7.7, 6.0, 0.86, 0.68, 1.0},
		{12, 8.0, 6.4, 0.80, 0.64, 1.1},
	}
	sp := specs[step]
	for i := 0; i < sp.count; i++ {
		angle := rot + float64(i)*(2*math.Pi/float64(sp.count))
		even := i%2 == 0
		r, hw, alpha := sp.altLen, sp.altHalfW, 1.0
		if even {
			r, hw = sp.len, sp.halfW
		} else if step == 1 {
			alpha = 0.62
		}
		c.fill(taperedRay(cx, cy, angle, r, hw), col, alpha)
	}
	if sp.coreGleam > 0 {
		gleamAlpha := 0.18
		if working {
			gleamAlpha = 0.35
			if step == 5 {
				gleamAlpha = 0.42
			}
		}
		c.fill(disc(cx, cy, sp.coreGleam), rgbWhite, gleamAlpha)
	}
}

func drawHelix(c *canvas, phase, hop float64, working bool, accent, ink rgb) {
	col := ink
	if working {
		col = accent
	}
	cx, cy := 9.0, 9.0+math.Sin(hop*math.Pi)*2.2
	base := 0.4 * 2 * math.Pi
	if working {
		base = phase * 2 * math.Pi
	}
	const tilt, amp = 0.38, 4.6
	proj := func(x, u float64) [2]float64 {
		return [2]float64{cx + x*math.Cos(tilt) - u*math.Sin(tilt), cy + x*math.Sin(tilt) + u*math.Cos(tilt)}
	}
	var strandA, strandB [][2]float64
	for s := 0; s <= 20; s++ {
		frac := float64(s) / 20.0
		theta := base + frac*5.0*0.78
		x, u := amp*math.Cos(theta), -5.8+frac*11.6
		strandA = append(strandA, proj(x, u))
		strandB = append(strandB, proj(-x, u))
	}
	type bead struct {
		x, y, z float64
	}
	var beads []bead
	for level := 0; level < 5; level++ {
		frac := float64(level) / 4.0
		theta := base + frac*5.0*0.78
		x, z, u := amp*math.Cos(theta), math.Sin(theta), -5.8+frac*11.6
		pa, pb := proj(x, u), proj(-x, u)
		beads = append(beads, bead{pa[0], pa[1], z}, bead{pb[0], pb[1], -z})
		rungAlpha := math.Min(0.45, math.Abs(z)*0.55)
		if rungAlpha > 0.08 {
			c.fill(segment(pa[0], pa[1], pb[0], pb[1], 0.95), ink, rungAlpha)
		}
	}
	for _, pts := range [][][2]float64{strandA, strandB} {
		for i := 1; i < len(pts); i++ {
			c.fill(segment(pts[i-1][0], pts[i-1][1], pts[i][0], pts[i][1], 0.95), col, 0.35)
		}
	}
	sort.Slice(beads, func(i, j int) bool { return beads[i].z < beads[j].z })
	for _, b := range beads {
		r, a := 1.50+0.50*b.z, 1.0
		if b.z < 0 {
			r, a = 1.05+0.45*(b.z+1), 0.28+0.30*(b.z+1)
		}
		c.fill(disc(b.x, b.y, r), col, a)
		if b.z > 0.35 {
			c.fill(disc(b.x-0.35, b.y+0.35, 0.45), rgbWhite, 0.55)
		}
	}
}

func drawLevitate(c *canvas, phase, hop float64, working bool, accent, ink rgb) {
	col := ink
	floatY := 0.0
	baseAlpha := 0.35
	if working {
		col = accent
		floatY = math.Sin(phase*2*math.Pi) * 1.4
		baseAlpha = 0.50 - floatY*0.08
	}
	jump := math.Sin(hop*math.Pi) * 2.4
	c.fill(ellipseRing(9.0, 2.6, 5.4-floatY*0.45, 1.3, 0.95, 0), col, baseAlpha)
	if working {
		c.fill(ellipseRing(9.0, 2.6, 2.6+phase*5.2, 0.65+phase*1.15, 0.75, 0), accent, (1-phase)*0.42)
	}
	cy := 11.0 + floatY + jump
	top := [2]float64{9.0, cy + 5.2}
	bottom := [2]float64{9.0, cy - 3.9}
	spin := 0.17 * 2 * math.Pi
	if working {
		spin = phase * 2 * math.Pi
	}
	var corners [4]struct {
		pt  [2]float64
		ang float64
	}
	for i := 0; i < 4; i++ {
		a := spin + float64(i)*(math.Pi/2)
		corners[i] = struct {
			pt  [2]float64
			ang float64
		}{[2]float64{9.0 + 4.8*math.Sin(a), cy + 0.2 - 0.85*math.Cos(a)}, a}
	}
	for i := 0; i < 4; i++ {
		pa, ang := corners[i].pt, corners[i].ang
		pb := corners[(i+1)%4].pt
		midA := ang + math.Pi/4
		if math.Cos(midA) < -0.05 {
			continue
		}
		light := -math.Sin(midA)
		upper, lower := mixRGB(col, rgbBlack, 0.10-0.22*light), mixRGB(col, rgbBlack, 0.32-0.20*light)
		if light >= 0 {
			upper = mixRGB(col, rgbWhite, 0.08+0.26*light)
			lower = mixRGB(col, rgbBlack, 0.22-0.08*light)
		}
		c.fill(triangle(top, pa, pb), upper, 1)
		c.fill(triangle(pa, bottom, pb), lower, 1)
		if math.Cos(midA) > 0.55 {
			c.fill(segment(top[0], top[1], pa[0], pa[1], 0.55), rgbWhite, 0.45)
		}
	}
}

func drawSpark(c *canvas, phase, hop float64, working bool, accent, ink rgb) {
	cx, cy := 9.0, 9.0+math.Sin(hop*math.Pi)*2.2
	pulse, tilt, col, innerAlpha := 0.88, 0.0, ink, 0.20
	if working {
		pulse = 0.80 + 0.20*math.Sin(phase*2*math.Pi)
		tilt = math.Sin(phase*2*math.Pi) * 0.14
		col = accent
		innerAlpha = 0.42
	}
	c.fill(curvedStar4(cx, cy, 7.6*pulse, 0.16, tilt), col, 1)
	c.fill(curvedStar4(cx, cy, 3.2*pulse, 0.18, tilt), rgbWhite, innerAlpha)
	if working {
		s1 := math.Pow(math.Max(0, math.Sin(phase*2*math.Pi)), 1.4)
		s2 := math.Pow(math.Max(0, math.Sin((phase+0.5)*2*math.Pi)), 1.4)
		c.fill(curvedStar4(cx+5.1, cy+4.9, 0.6+2.1*s1, 0.20, 0), accent, 0.35+0.65*s1)
		c.fill(curvedStar4(cx-5.2, cy-4.7, 0.5+1.8*s2, 0.20, 0), accent, 0.30+0.70*s2)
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
	col := ink
	if working {
		col = accent
	}
	cx, cy := 9.0, 9+math.Sin(hop*math.Pi)*2.2
	c.fill(ring(cx, cy, 6.8, 0.9), ink, 0.30)
	c.fill(disc(cx, cy, 2.7), ink, 1)
	c.fill(disc(cx-0.6, cy+0.6, 0.85), rgbWhite, 0.35)
	angle := 0.125 * 2 * math.Pi
	if working {
		angle = phase * 2 * math.Pi
		for step := 1; step <= 6; step++ {
			frac := float64(step) / 6.0
			tailA := angle - frac*(72.0*math.Pi/180.0)
			c.fill(disc(cx+6.8*math.Cos(tailA), cy+6.8*math.Sin(tailA), 1.5-frac*1.05), col, 0.55-frac*0.47)
		}
	}
	mx, my := cx+6.8*math.Cos(angle), cy+6.8*math.Sin(angle)
	c.fill(disc(mx, my, 2.1), col, 1)
	c.fill(disc(mx-0.45, my+0.45, 0.6), rgbWhite, 0.45)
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
