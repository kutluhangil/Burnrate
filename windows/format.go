package main

import (
	"embed"
	"encoding/json"
	"fmt"
	"math"
	"strings"
	"time"
)

//go:embed frontend
var frontend embed.FS

// translations maps English text to Turkish; the window reads the same file.
var translations = func() map[string]string {
	m := map[string]string{}
	if data, err := frontend.ReadFile("frontend/tr.json"); err == nil {
		_ = json.Unmarshal(data, &m)
	}
	return m
}()

// language resolves "system" to "tr" or "en".
func language(pref string) string {
	if pref == "system" {
		if strings.HasPrefix(systemLanguage(), "tr") {
			return "tr"
		}
		return "en"
	}
	return pref
}

// tr translates for the Go side: the tray menu, tooltip and notifications.
func tr(lang, text string) string {
	if lang == "tr" {
		if t, ok := translations[text]; ok {
			return t
		}
	}
	return text
}

var symbols = map[string]string{"USD": "$", "EUR": "€", "TRY": "₺"}

// display is the chosen currency and its rate: typed in by hand, else downloaded, else USD.
func display(p Preferences, s *snapshot) (string, float64) {
	if p.Currency == "USD" {
		return "USD", 1
	}
	if r := p.ManualRates[p.Currency]; r > 0 {
		return p.Currency, r
	}
	if s != nil && s.FX != nil {
		if r := s.FX.Rates[p.Currency]; r > 0 {
			return p.Currency, r
		}
	}
	return "USD", 1
}

// money shows $1,523 from 1,000 up and $12.40 below; Turkish swaps the separators.
func money(usd, rate float64, code, lang string) string {
	v := usd * rate
	digits := 2
	if math.Abs(v) >= 1000 {
		digits = 0
	}
	text := groupThousands(fmt.Sprintf("%.*f", digits, v))
	if lang == "tr" {
		text = strings.NewReplacer(",", ".", ".", ",").Replace(text)
	}
	return symbols[code] + text
}

func groupThousands(s string) string {
	whole, frac, _ := strings.Cut(s, ".")
	neg := strings.HasPrefix(whole, "-")
	whole = strings.TrimPrefix(whole, "-")
	var b strings.Builder
	for i, r := range whole {
		if i > 0 && (len(whole)-i)%3 == 0 {
			b.WriteByte(',')
		}
		b.WriteRune(r)
	}
	out := b.String()
	if frac != "" {
		out += "." + frac
	}
	if neg {
		out = "-" + out
	}
	return out
}

// tokens shows 1.2K, 34M, 1.5B.
func tokens(n int64, lang string) string {
	for _, u := range []struct {
		size   float64
		suffix string
	}{{1e9, "B"}, {1e6, "M"}, {1e3, "K"}} {
		if float64(n) >= u.size {
			scaled := float64(n) / u.size
			text := fmt.Sprintf("%.0f", scaled)
			if scaled < 100 {
				text = strings.TrimSuffix(strings.TrimRight(fmt.Sprintf("%.1f", scaled), "0"), ".")
			}
			if lang == "tr" {
				text = strings.ReplaceAll(text, ".", ",")
			}
			return text + u.suffix
		}
	}
	return fmt.Sprint(n)
}

var enWorkingVerbs = []string{
	"Accomplishing…", "Alchemizing…", "Bamboozling…", "Befuddling…", "Booping…",
	"Brewing…", "Calibrating…", "Cogitating…", "Combobulating…", "Concocting…",
	"Crunching…", "Crystallizing…", "Deliberating…", "Discombobulating…", "Distilling…",
	"Flibbertigibbeting…", "Frolicking…", "Gallivanting…", "Harmonizing…", "Hullaballooing…",
	"Improvising…", "Juggling…", "Lollygagging…", "Marinating…", "Mulling…",
	"Noodling…", "Orchestrating…", "Percolating…", "Polishing…", "Pondering…",
	"Pontificating…", "Puzzling…", "Recombobulating…", "Reticulating…", "Ruminating…",
	"Schlepping…", "Simmering…", "Spelunking…", "Sublimating…", "Transmuting…",
}

var trWorkingVerbs = []string{
	"Demliyor…", "Fokurduyor…", "Harmanlıyor…", "Kurcalıyor…", "Çalkalıyor…",
	"Damıtıyor…", "Yoğuruyor…", "Tıngırdatıyor…", "Kafa yoruyor…", "İnce eliyor…",
	"Sık dokuyor…", "Kıvama getiriyor…", "Düğümlüyor…", "Çözümlüyor…", "Bileyliyor…",
	"Törpülüyor…", "Köpürtüyor…", "Kurguluyor…", "Kıvılcımlıyor…", "Filizlendiriyor…",
	"Kristalleştiriyor…", "Pişiriyor…", "Süzüyor…", "Parlatıyor…", "Rötuşluyor…",
	"Derinlere dalıyor…", "Mırıldanıyor…", "Tartıp biçiyor…", "Ayar çekiyor…", "Sihir karıştırıyor…",
	"İlham topluyor…", "Zihin yürütüyor…", "Tüttürüyor…", "Örüyor…", "Karıştırıyor…",
	"Cila atıyor…", "Isıtıyor…", "Şekillendiriyor…", "Eşeliyor…", "Tasarlıyor…",
}

func workingVerb(startedAt, now time.Time, lang string) string {
	verbs := enWorkingVerbs
	if lang == "tr" {
		verbs = trWorkingVerbs
	}
	elapsedS := max(0, int(now.Sub(startedAt).Seconds()))
	seed := int(startedAt.Unix())
	if seed < 0 {
		seed = -seed
	}
	return verbs[(seed+elapsedS/4)%len(verbs)]
}

func elapsedClock(d time.Duration) string {
	total := max(0, int(d.Seconds()))
	if total >= 3600 {
		return fmt.Sprintf("%d:%02d:%02d", total/3600, (total%3600)/60, total%60)
	}
	return fmt.Sprintf("%d:%02d", total/60, total%60)
}

func workingSuffix(p Preferences, startedAt, now time.Time, lang string) string {
	if !p.ShowWorkingText && !p.ShowWorkingTimer {
		return ""
	}
	var parts []string
	if p.ShowWorkingText {
		parts = append(parts, workingVerb(startedAt, now, lang))
	}
	if p.ShowWorkingTimer {
		parts = append(parts, elapsedClock(now.Sub(startedAt)))
	}
	return strings.Join(parts, " ")
}
