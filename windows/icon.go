package main

import (
	"bytes"
	"embed"
	"encoding/json"
	"image"
	"image/color"
	"image/png"
	"math"
	"sync"
)

//go:embed sprites/*
var spritesFS embed.FS

type spriteManifest struct {
	Idle           string            `json:"idle"`
	DefaultWorking string            `json:"defaultWorking"`
	Working        map[string]string `json:"working"`
	Clips          map[string]struct {
		Frames int     `json:"frames"`
		FPS    float64 `json:"fps"`
		Width  int     `json:"width"`
		Height int     `json:"height"`
	} `json:"clips"`
}

type loadedSpriteClip struct {
	id     string
	frames int
	fps    float64
	width  int
	height int
	img    *image.NRGBA
}

var (
	spriteOnce         sync.Once
	spriteManifestData spriteManifest
	spriteClips        map[string]loadedSpriteClip
)

func loadSprites() {
	spriteOnce.Do(func() {
		spriteClips = map[string]loadedSpriteClip{}
		raw, err := spritesFS.ReadFile("sprites/manifest.json")
		if err != nil || json.Unmarshal(raw, &spriteManifestData) != nil {
			return
		}
		for id, meta := range spriteManifestData.Clips {
			pngData, err := spritesFS.ReadFile("sprites/" + id + ".png")
			if err != nil {
				continue
			}
			decoded, err := png.Decode(bytes.NewReader(pngData))
			if err != nil || meta.Frames <= 0 || meta.Width <= 0 || meta.Height <= 0 {
				continue
			}
			nrgba := toNRGBA(decoded)
			spriteClips[id] = loadedSpriteClip{
				id: id, frames: meta.Frames, fps: max(1.0, meta.FPS), width: meta.Width, height: meta.Height, img: nrgba,
			}
		}
	})
}

func toNRGBA(src image.Image) *image.NRGBA {
	if img, ok := src.(*image.NRGBA); ok {
		return img
	}
	b := src.Bounds()
	dst := image.NewNRGBA(image.Rect(0, 0, b.Dx(), b.Dy()))
	for y := 0; y < b.Dy(); y++ {
		for x := 0; x < b.Dx(); x++ {
			dst.Set(x, y, src.At(b.Min.X+x, b.Min.Y+y))
		}
	}
	return dst
}

func resolveSpriteClip(working bool, provider string) (loadedSpriteClip, bool) {
	loadSprites()
	id := spriteManifestData.Idle
	if working {
		if cid, ok := spriteManifestData.Working[provider]; ok {
			id = cid
		} else {
			id = spriteManifestData.DefaultWorking
		}
	}
	if clip, ok := spriteClips[id]; ok {
		return clip, true
	}
	clip, ok := spriteClips[spriteManifestData.DefaultWorking]
	return clip, ok
}

func spriteClipInfo(working bool, provider string) (id string, frames int, fps float64) {
	clip, ok := resolveSpriteClip(working, provider)
	if !ok {
		return "fallback", 1, 12
	}
	return clip.id, clip.frames, clip.fps
}

// renderIcon slices and scales one animation frame from the embedded Lottie sprite strip as PNG.
func renderIcon(kind string, phase float64, working bool, provider string, size int) []byte {
	_ = kind
	dst := image.NewNRGBA(image.Rect(0, 0, size, size))
	clip, ok := resolveSpriteClip(working, provider)
	if !ok || size <= 0 {
		var b bytes.Buffer
		_ = png.Encode(&b, dst)
		return b.Bytes()
	}

	wrapped := phase - math.Floor(phase)
	idx := int(wrapped * float64(clip.frames))
	if idx < 0 {
		idx = 0
	} else if idx >= clip.frames {
		idx = clip.frames - 1
	}

	scale := math.Min(float64(size)/float64(clip.width), float64(size)/float64(clip.height))
	drawW := float64(clip.width) * scale
	drawH := float64(clip.height) * scale
	ox := (float64(size) - drawW) / 2
	oy := (float64(size) - drawH) / 2
	frameX := idx * clip.width

	sample := func(sx, sy int) (r, g, b, a float64) {
		if sx < 0 || sx >= clip.width || sy < 0 || sy >= clip.height {
			return 0, 0, 0, 0
		}
		c := clip.img.NRGBAAt(frameX+sx, sy)
		af := float64(c.A) / 255
		return float64(c.R) * af, float64(c.G) * af, float64(c.B) * af, af
	}

	for py := 0; py < size; py++ {
		v := (float64(py)+0.5-oy)/drawH*float64(clip.height) - 0.5
		if v < -0.5 || v >= float64(clip.height)-0.5 {
			continue
		}
		y0 := int(math.Floor(v))
		fy := v - float64(y0)
		for px := 0; px < size; px++ {
			u := (float64(px)+0.5-ox)/drawW*float64(clip.width) - 0.5
			if u < -0.5 || u >= float64(clip.width)-0.5 {
				continue
			}
			x0 := int(math.Floor(u))
			fx := u - float64(x0)

			r00, g00, b00, a00 := sample(x0, y0)
			r10, g10, b10, a10 := sample(x0+1, y0)
			r01, g01, b01, a01 := sample(x0, y0+1)
			r11, g11, b11, a11 := sample(x0+1, y0+1)

			w00 := (1 - fx) * (1 - fy)
			w10 := fx * (1 - fy)
			w01 := (1 - fx) * fy
			w11 := fx * fy

			a := a00*w00 + a10*w10 + a01*w01 + a11*w11
			if a <= 1e-4 {
				continue
			}
			r := (r00*w00 + r10*w10 + r01*w01 + r11*w11) / a
			g := (g00*w00 + g10*w10 + g01*w01 + g11*w11) / a
			b := (b00*w00 + b10*w10 + b01*w01 + b11*w11) / a
			dst.SetNRGBA(px, py, color.NRGBA{
				R: uint8(math.Round(min(255, max(0, r)))),
				G: uint8(math.Round(min(255, max(0, g)))),
				B: uint8(math.Round(min(255, max(0, b)))),
				A: uint8(math.Round(min(255, max(0, a*255)))),
			})
		}
	}

	var b bytes.Buffer
	_ = png.Encode(&b, dst)
	return b.Bytes()
}
