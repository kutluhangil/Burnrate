# UsageAI-Bar — v0.4.0 Uygulama Planı (Yeni Animasyonlar, Çalışma Yazısı ve Hata Düzeltmeleri)

> **Durum (2026-12-08):** Uygulandı; özet ve kontrol sonucu `docs/RAPOR-v0.4.0.md`. **Faz 1 geçersiz:**
> `unicode`, `helix`, `levitate`, `spark` animasyonları commit `0fd654f` ile kaldırıldı, yerine Lottie'den
> basılmış Claude maskotu geldi. Uygulama sonra **Burnrate** adını aldı; devamı `docs/PLAN-v0.5.0-burnrate.md`.
> Bu belge geçmiş kaydı olarak olduğu gibi bırakıldı (eski adlar ve yollar burada güncellenmedi).

> Bu belge Claude Code veya başka bir geliştirme ajanının `UsageAI-Bar` üzerinde faz faz doğrudan uygulayabilmesi için hazırlanmıştır. Her faz bağımsız doğrulanabilir ve mevcut testleri bozmadan ilerler.

---

## Referans Notu: Menü Çubuğundaki `"Claude can see your sessions and type prompts"` Göstergesi

- **Kaynak:** Bu öğe `UsageAI-Bar`'a değil, `/Applications/Orbiterm.app` uygulamasının yerleşik MCP köprüsüne (`--mcp-bridge`, `/Applications/Orbiterm.app/Contents/Resources/web/i18n/en/system.json` → `mcp.tray.type`) aittir.
- **UsageAI-Bar İlişkisi:** UsageAI-Bar yalnızca yerel log dosyalarını salt okunur biçimde okur (`~/.claude/projects`, `~/.codex/sessions`, `~/.gemini/`). Orbiterm MCP köprüsü olmadan da eksiksiz çalışır.
- **Karar:** İsterseniz menü çubuğundan güvenle **Turn off** ile kapatabilirsiniz; UsageAI-Bar'ın çalışmasını ve canlı etkinlik tespitini etkilemez.

---

## Kapsam

### Kapsam İçi
1. **Yeni menü çubuğu animasyonları ve sağlayıcıya göre otomatik mod (`Auto`, `Unicode`, `Helix`, `Levitate`, `Spark`)** — `Orbit` ve `Bars` zaten mevcut; Anthropic'in `Clawd™` maskotu `CLAUDE.md` kuralı gereği eklenmez, her sağlayıcı için özgün geometrik vektörel animasyon çizilir (`Auto` modunda Claude → `Unicode`, Codex → `Helix`, Antigravity → `Levitate`, Gemini → `Spark`).
2. **Menü çubuğunda yan yana canlı çalışma yazısı (`showWorkingText`) ve süre sayacı (`showWorkingTimer`)** — `"$10,60 · Demliyor…"` / `"$10.60 · Percolating…"` biçiminde Claude Code tarzı 40 EN / 40 TR eğlenceli fiil ve isteğe bağlı `0:42` canlı sayaç.
3. **Genel taramada doğrulanan 7 Kritik / Yüksek hata.**
4. **Genel taramada doğrulanan 8 Orta hata grubu.**

### Kapsam Dışı (Bilinçli Olarak Dokunulmayacaklar)
- "Yeni Eklemeler İçin Mimari Notlar" başlığındaki maddeler:
  - Sağlayıcı kayıt soyutlaması / çoklu sabit liste refactor'ü,
  - `ledger.gob` → SQLite şema göçü,
  - `fx.go` / `Stater` mimari yeniden yazımı,
  - `docs/API.md`, `core/testdata/snapshot-v1.json`, `docs/BENIM-YAPACAKLARIM.md` düzenlemeleri,
  - Platformlar arası eksik özellik eşitliği (Windows'a `--rescan` veya PNG paylaşım kartı ekleme vb. — yalnızca hata düzeltmeleri ve yeni animasyon/çalışma yazısı üç platforma uygulanır).

### Değişmez Repo Kuralları (`CLAUDE.md`)
- Loglar salt okunur açılır (`mode=ro`); prompt/yanıt metni asla okunmaz.
- Boşta (idle) menü çubuğu / tepsi zamanlayıcısı çalışmaz (`%0` CPU).
- Anthropic Clawd veya sağlayıcı logosu kopyalanmaz; sağlayıcılar yalnız renkle ayırt edilir.
- `git commit` ve `git push` yalnız Kutluhan açıkça istediğinde, AI imzası olmadan yapılır.

---

## Faz 1 — Yeni Menü Çubuğu Animasyonları & Otomatik Sağlayıcı Modu (`Auto`, `Unicode`, `Helix`, `Levitate`, `Spark`) [macOS, Linux, Windows]

- [x] **Hedef:** Mevcut `bit`, `orbit`, `bars`, `none` seçeneklerine üç platformda da `auto` (çalışan AI sağlayıcısına göre otomatik karakter), `unicode`, `helix`, `levitate` ve `spark` animasyonlarını eklemek (`orbit` zaten var; `Clawd™` kural gereği eklenmez; varsayılan karakter `"bit"` kalır).

### Görsel / Vektörel Tasarım Spesifikasyonu (3 platformda birebir aynı geometri, `18×18` birim kutu, y yukarı)

0. **`auto` (Otomatik Sağlayıcı Modu):**
   - Çalışan AI sağlayıcısına göre animasyonu otomatik seçer:
     - `claude` → `unicode` (mercan/ember `#D97757`, 10 adımlı ping-pong `· ✢ ✳ ✶ ✻ ✽` yıldız patlaması)
     - `codex` → `helix` (indigo `#7A8CFF`, çift eksenli dönen geometrik sarmal/halka)
     - `antigravity` → `levitate` (zümrüt `#5FBF7A`, yerçekimsiz yükselen-alçalan prizma + alt dalga + yükselen parçacıklar)
     - `gemini` → `spark` (gök mavisi `#6BA8FF`, 4 uçlu nefes alan yıldız + köşe kıvılcımları)
   - Boşta (`working == false`): son çalışan sağlayıcının durgun silueti (`ink` rengi), timer kapalı (`%0` CPU).

1. **`unicode` (Unicode Spinner — Claude):**
   - Terminaldeki `· ✢ ✳ ✶ ✻ ✽` dizisinden esinlenen **6 aşamalı ping-pong vektörel yıldız/patlama** (`0 → 1 → 2 → 3 → 4 → 5 → 4 → 3 → 2 → 1`, toplam **10 adım**). Font glifine bağlı kalmamak için tamamen saf vektör çizilir; Linux/Windows'ta tofu veya eksik glif riski oluşmaz.
   - **Adımlar:**
     - Adım `0` (`·`): merkez nokta (yarıçap `1.8`).
     - Adım `1` (`✢`): 4 kısa eksen ışını (uzunluk `4.6`, kalınlık `1.5`).
     - Adım `2` (`✳`): 6 ışın (uzunluk `6.0`, kalınlık `1.35`).
     - Adım `3` (`✶`): 8 ışın, ana/çapraz dönüşümlü (uzunluk `6.8` / `4.8`, kalınlık `1.3`).
     - Adım `4` (`✻`): 8 kalın ışın + merkez çekirdek (uzunluk `7.2`, kalınlık `1.65`, yarıçap `1.8`).
     - Adım `5` (`✽`): 12 ışın tam güneş patlaması (uzunluk `7.6`, kalınlık `1.3`, merkez disk `2.0`).
   - **Durumlar:**
     - `working == true`: `phase` boyunca 10 adımlı ping-pong + hafif açısal dönme (`phase * 60°`) + `accent` rengi.
     - `working == false` (idle): sabit Adım `3` (`✶`) pozu, `ink` rengi.
     - `hop > 0`: `sin(hop * π) * 3` dikey sıçrama + geçici Adım `5` (`✽`) patlaması.
   - **Kare optimizasyonu (macOS, Linux, Windows):** `phase` 10 adıma yuvarlanır (`floor(phase * 10) / 10`), gereksiz kare gönderilmez.

2. **`helix` (Sarmal — Codex):**
   - Merkezde iki çapraz elips halka (`±30°` eğimli, yarıçaplar `7.0 × 3.4`), `working` iken `phase * 2π` açısıyla iki zıt fazda parlak düğüm iki halka boyunca akar ve eksen yavaşça döner; merkezde küçük çekirdek (`r = 1.7`).
   - `working == true`: düğümler `accent`, halkalar `ink` (%45 saydam); `working == false`: sabit `ink`; `hop > 0`: `sin(hop * π) * 3` dikey sıçrama.

3. **`levitate` (Süzülüş — Antigravity):**
   - Alt kısımda yatay yerçekimi halkası (yassı elips, `12×3.2`, `%40` `ink`), üstünde havada süzülen keskin 4 köşeli prizma/elmas (`working` iken `sin(phase * 2π) * 1.8` süzülür + 2 yan parçacık yukarı yükselir, `accent`; idle iken sabit `ink`).

4. **`spark` (Kıvılcım — Gemini):**
   - 4 uçlu keskin içbükey yıldız (astroid/diamond spark) + 2 çapraz köşe kıvılcımı.
   - `working == true`: ana yıldız nefes alır (`scale = 0.72 + 0.28 * abs(sin(phase * π))`), hafif salınır (`sin(phase * 2π) * 0.25 rad`), iki karşı köşede faz kaymalı küçük kıvılcımlar parlayıp söner (`accent`); idle iken sabit `ink`.
   - `hop > 0`: `sin(hop * π) * 3` dikey sıçrama + parlama.

### Dosya Değişiklikleri

#### macOS (`app/`)
- [x] `app/Packages/UsageKit/Sources/UsageUI/Preferences.swift` (`Mascot` enum, satır 11–14):
  - `case auto, bit, unicode, helix, levitate, spark, orbit, bars, none` ve `resolved(for provider: String) -> Mascot` ekle.
- [x] `app/Packages/UsageKit/Sources/UsageUI/MenuBarSprites.swift`:
  - `SpriteState` içine `public var provider: String = "claude"` ekle.
  - `draw(_:_:in:)` içinde `kind.resolved(for: s.provider)` çağır; `.unicode`, `.helix`, `.levitate`, `.spark` çizimlerini ekle.
- [x] `app/App/Sources/StatusItemController.swift` (`render()`, satır 78–90):
  - `resolved = prefs.character.resolved(for: lastProvider)` üzerinden `pose` hesapla (`.bit` → 4 adım, `.unicode` → 10 adım, diğerleri sürekli `phase`); `SpriteState(..., provider: lastProvider)` geçir.
- [x] `app/Packages/UsageKit/Sources/UsageUI/SettingsCharacter.swift`:
  - 9 seçenek (`Auto`, `Bit`, `Unicode`, `Helix`, `Levitate`, `Spark`, `Orbit`, `Bars`, `None`) için `3×3` düzenli kapsül grid kullan; `SpritePreview` `.auto` seçiliyken 4 sağlayıcıyı (`claude`, `codex`, `antigravity`, `gemini`) `2.2` sn'de bir döndürerek gösterip altında aktif sağlayıcı + animasyon etiketini göstersin.
- [x] `app/l10n/tr.json` + `scripts/l10n.py`:
  - `"Auto": "Otomatik"`, `"Unicode": "Unicode"`, `"Helix": "Sarmal"`, `"Levitate": "Süzülüş"`, `"Spark": "Kıvılcım"` ekle ve `python3 scripts/l10n.py` ile `.xcstrings` kataloglarını yenile.
- [x] `app/Packages/UsageKit/Tests/UsageUITests/PreferencesTests.swift`:
  - `Mascot.auto` (`resolved(for:)`), `.unicode`, `.helix`, `.levitate`, `.spark` için `MenuBarRenderer.image` genişlik ve `UserDefaults` persistence testleri ekle.

#### Linux (`linux/`)
- [x] `linux/usageai_bar/config.py` (satır 14): `CHARACTERS = ("auto", "bit", "unicode", "helix", "levitate", "spark", "orbit", "bars", "none")`.
- [x] `linux/usageai_bar/tray/sprites.py`: `KINDS` güncelle, `PROVIDER_KINDS` ve `resolve_kind(kind, provider)` ekle; `_unicode`, `_helix`, `_levitate`, `_spark` Cairo çizimlerini yaz, `render(..., provider="claude")` ekle.
- [x] `linux/usageai_bar/ui/app.py` (`_render_tray`): `resolved = sprites.resolve_kind(kind, self._lead)`, `unicode` için 10 adım snap ve `provider=self._lead` aktar.
- [x] `linux/usageai_bar/ui/preferences.py` (`_character`): `names` sözlüğüne `"auto"`, `"unicode"`, `"helix"`, `"levitate"`, `"spark"` ekle.
- [x] `linux/usageai_bar/tr.json`: Yeni çevirileri ekle (kullanılmayan anahtar bırakma).
- [x] `linux/tests/test_logic.py`: `resolve_kind` ve yeni karakterlerin doğrulama/yükleme testini ekle.

#### Windows (`windows/`)
- [x] `windows/prefs.go`: `characters = []string{"auto", "bit", "unicode", "helix", "levitate", "spark", "orbit", "bars", "none"}`.
- [x] `windows/icon.go`: `resolveCharacter(kind, provider)`, geometri yardımcıları (`segment`, `diamond`, `star4`, `ellipseRing`), `drawUnicode`, `drawHelix`, `drawLevitate`, `drawSpark` + `renderIcon()` switch kolları (`"auto"` → `drawUnicode`).
- [x] `windows/tray.go` (`drawIcon`): `resolveCharacter(a.prefs.Character, workingProvider)` kullan; `unicode` için 10 adımlı phase snap ekle.
- [x] `windows/frontend/app.js`, `windows/frontend/style.css`, `windows/frontend/tr.json`:
  - `generalTab()` karakter `pills(...)` listesine 9 seçeneği ekle; `.pills` için `flex-wrap: wrap` desteği ekle.
  - `node site/scripts/sync-tour.mjs` ile tur dosyalarını eşitle.
- [x] `windows/app_test.go`: `resolveCharacter` ve tüm `characters` için `TestIconsRender` + `Preferences.normalized()` testleri ekle.

### Faz 1 Doğrulama
```bash
cd app/Packages/UsageKit && swift test && cd ../.. && swiftlint lint --strict && cd .. && python3 scripts/l10n.py --check
cd linux && python3 -m unittest discover -s tests
cd windows && gofmt -l . && go vet ./... && go test -race ./... && GOOS=windows go vet ./...
node site/scripts/sync-tour.mjs --check
```

---

## Faz 2 — Menü Çubuğunda Yan Yana Çalışma Yazısı ("$10,60 · Demliyor…") & Süre Sayacı [macOS, Linux, Windows]

- [x] **Hedef:** Herhangi bir AI oturumu (`claude`, `codex`, `antigravity`, `gemini`) çalışırken menü çubuğunda tutarın yanında (`$10,60 · Demliyor…` / `$10.60 · Percolating…`) Claude Code `spinnerVerbs` tarzı eğlenceli durum kelimeleri ve isteğe bağlı canlı çalışma süresi (`0:42`) göstermek. Boşta `%0` CPU kuralı kesinlikle bozulmaz.

### Tasarım Kararları
- **Yeni Tercihler:**
  - `showWorkingText: Bool` (JSON: `show_working_text`, varsayılan: `true`).
  - `showWorkingTimer: Bool` (JSON: `show_working_timer`, varsayılan: `false`).
- **Claude Code Tarzı Kelime Havuzu (40 EN + 40 TR, ~4 saniyede bir döner):**
  - **EN:** `Accomplishing…`, `Alchemizing…`, `Bamboozling…`, `Befuddling…`, `Booping…`, `Brewing…`, `Calibrating…`, `Cogitating…`, `Combobulating…`, `Concocting…`, `Crunching…`, `Crystallizing…`, `Deliberating…`, `Discombobulating…`, `Distilling…`, `Flibbertigibbeting…`, `Frolicking…`, `Gallivanting…`, `Harmonizing…`, `Hullaballooing…`, `Improvising…`, `Juggling…`, `Lollygagging…`, `Marinating…`, `Mulling…`, `Noodling…`, `Orchestrating…`, `Percolating…`, `Polishing…`, `Pondering…`, `Pontificating…`, `Puzzling…`, `Recombobulating…`, `Reticulating…`, `Ruminating…`, `Schlepping…`, `Simmering…`, `Spelunking…`, `Sublimating…`, `Transmuting…`
  - **TR:** `Demliyor…`, `Fokurduyor…`, `Harmanlıyor…`, `Kurcalıyor…`, `Çalkalıyor…`, `Damıtıyor…`, `Yoğuruyor…`, `Tıngırdatıyor…`, `Kafa yoruyor…`, `İnce eliyor…`, `Sık dokuyor…`, `Kıvama getiriyor…`, `Düğümlüyor…`, `Çözümlüyor…`, `Bileyliyor…`, `Törpülüyor…`, `Köpürtüyor…`, `Kurguluyor…`, `Kıvılcımlıyor…`, `Filizlendiriyor…`, `Kristalleştiriyor…`, `Pişiriyor…`, `Süzüyor…`, `Parlatıyor…`, `Rötuşluyor…`, `Derinlere dalıyor…`, `Mırıldanıyor…`, `Tartıp biçiyor…`, `Ayar çekiyor…`, `Sihir karıştırıyor…`, `İlham topluyor…`, `Zihin yürütüyor…`, `Tüttürüyor…`, `Örüyor…`, `Karıştırıyor…`, `Cila atıyor…`, `Isıtıyor…`, `Şekillendiriyor…`, `Eşeliyor…`, `Tasarlıyor…`
  - Dil seçimi uygulamanın dil tercihini (`en` / `tr` / `system`) izler.
  - Kelime indeksi: oturumun `startedAt` zamanından geçen saniyeye göre `(seed + floor(elapsed / 4)) % count` (sabit ve titreşimsiz; her oturum başlangıç saniyesinden farklı offset alır).
- **Süre Sayacı Biçimi (`formatElapsed`):**
  - `< 3600 sn`: `M:SS` (ör. `0:08`, `2:15`, `14:03`).
  - `>= 3600 sn`: `H:MM:SS` (ör. `1:04:12`).
  - Kaynak: en aktif çalışan oturumun (`working.max(by: lastEventAt)`) `startedAt` alanı (`max(0, now - startedAt)`).
- **Menü Çubuğu Metin Formatı (Yan Yana):**
  - **Boşta (`!isWorking`):** Yalnız normal `menuText` (`"$10,60"`, `"1.2M"` veya boş); timer çalışmaz.
  - **Çalışırken (`isWorking`) ve `base` doluysa (`"$10,60"`):**
    - `showWorkingText == true && showWorkingTimer == true` → `"$10,60 · Demliyor… 0:42"`
    - `showWorkingText == true && showWorkingTimer == false` → `"$10,60 · Demliyor…"`
    - `showWorkingText == false && showWorkingTimer == true` → `"$10,60 · 0:42"`
    - İkisi de `false` → `"$10,60"` kalır.
  - **Çalışırken (`isWorking`) ve `base` boşsa (`menuText == none`):**
    - `"Demliyor…"` / `"Demliyor… 0:42"` / `"0:42"` veya boş.
- **Zamanlayıcı / CPU Hijyeni:**
  - Boşta (`!isWorking && hopStarted == nil`): Timer `nil` (`%0` CPU).
  - Çalışırken karakter animasyonu açıksa mevcut 12 FPS (macOS) / 8 FPS (Linux) timer'ı metni de günceller; `lastFrame` aynıysa redraw atlanır.
  - Çalışırken karakter `.none` veya Reduce Motion açık ama `showWorkingText || showWorkingTimer` açıksa yalnız **1 Hz (1 sn)** düşük frekanslı timer çalışır; oturum bitince durur.

### Dosya Değişiklikleri

#### macOS (`app/`)
- [x] Yeni dosya: `app/Packages/UsageKit/Sources/UsageUI/WorkingStatus.swift`:
  - 40 EN + 40 TR fiil havuzu, `verb(startedAt:now:language:)`, `elapsed(since:now:)` ve `menuLabel(base:showText:showTimer:startedAt:now:language:)`.
- [x] `app/Packages/UsageKit/Sources/UsageUI/Preferences.swift`:
  - `showWorkingText` (default `true`) ve `showWorkingTimer` (default `false`) `UserDefaults` anahtarlarını ekle.
- [x] `app/App/Sources/StatusItemController.swift`:
  - `menuText` çalışırken `WorkingStatus.menuLabel(...)` döndürsün (`"$10,60 · Demliyor…"`).
  - `updateTimer()` / `advance()`: karakter animasyonu aktifken `1/12` sn, yalnız metin/sayaç aktifken `1.0` sn (`1 Hz`) timer kur; interval değişince timer'ı yenile; boşta `nil`.
- [x] `app/Packages/UsageKit/Sources/UsageUI/SettingsCharacter.swift`:
  - **"Show status words"** (`Durum yazılarını göster`) ve **"Show elapsed timer"** (`Çalışma sayacını göster`) anahtarlarını ekle.
- [x] `app/l10n/tr.json` + `python3 scripts/l10n.py`: yeni UI dizgilerini ekle ve `.xcstrings` kataloglarını güncelle.
- [x] `app/Packages/UsageKit/Tests/UsageUITests/PreferencesTests.swift`: `WorkingStatus` (40'ar fiil, 4 sn rotasyon, `0:08` / `1:02:05` biçimleme, `"$10,60 · ..."` yan yana format, boş `base`) ve tercih persistence testleri.

#### Linux (`linux/`)
- [x] `linux/usageai_bar/config.py`: `show_working_text: bool = True`, `show_working_timer: bool = False`.
- [x] `linux/usageai_bar/fmt.py`: `EN_VERBS` (40), `TR_VERBS` (40), `working_verb`, `elapsed_clock`, `working_menu_label`.
- [x] `linux/usageai_bar/ui/app.py` (`_menu_text`, `_update_animation`, `_tick`):
  - `_menu_text()` çalışırken yan yana `working_menu_label(...)` döndürsün.
  - `_update_animation()` yalnız metin/sayaç aktifse `1000 ms` (1 Hz) timer kurabilsin ve boşta durdursun.
- [x] `linux/usageai_bar/ui/preferences.py`: `_character()` sayfasına iki switch satırı ekle.
- [x] `linux/usageai_bar/tr.json` + `linux/tests/test_logic.py`: çeviri ve birim testleri.

#### Windows (`windows/`)
- [x] `windows/prefs.go`: `ShowWorkingText bool` (`json:"show_working_text"`, default `true`), `ShowWorkingTimer bool` (`json:"show_working_timer"`, default `false`).
- [x] `windows/format.go` & `windows/tray.go`:
  - 40 EN + 40 TR fiil havuzu, `workingVerb`, `elapsedClock`, `workingSuffix`; tepsi tooltip/menü başlığında aktif çalışma yazısı (` · <verb> [timer]`) ve çalışırken 1 sn güncelleme (boşta %0 CPU).
- [x] `windows/frontend/app.js` & `windows/frontend/tr.json` + `node site/scripts/sync-tour.mjs`:
  - Ayarlar → Tepsi kartına iki switch ekle.
- [x] `windows/app_test.go`: yeni tercihler ve çalışma yazısı/sayaç format testleri.

### Faz 2 Ara Deneme & Doğrulama (Kullanıcının "Öncelikle bunları bir dene" isteği)
```bash
cd app/Packages/UsageKit && swift test && cd ../.. && swiftlint lint --strict && cd .. && python3 scripts/l10n.py --check
cd linux && python3 -m unittest discover -s tests
cd windows && gofmt -l . && go vet ./... && go test -race ./... && GOOS=windows go vet ./...
node site/scripts/sync-tour.mjs --check
cd app && xcodegen generate && xcodebuild -project UsageAIBar.xcodeproj -scheme UsageAIBar -configuration Debug -derivedDataPath build/DerivedData -quiet build
```
- **Canlı Deneme:** Derlenen macOS uygulamasını çalıştırıp menü çubuğunda `Auto` + 4 sağlayıcıya özgü animasyonları (`Unicode`, `Helix`, `Levitate`, `Spark`) ve `"$10,60 · Demliyor…"` yan yana çalışma yazısı/sayacını gözlemle; oturum bitince `%0` CPU ve normal `$10,60` görünümüne döndüğünü doğrula.

---

## Faz 3 — `core/` Kritik & Yüksek Hata Düzeltmeleri (Bulgu 1–4)

### 3.1 macOS Abonelik Kotası `"windows": null` & `Plan` Kaybı
- [x] `core/internal/engine/quotas.go` (satır 35–40):
  - Yalnız `prev, ok := last[p.ID]; ok` ve `len(prev.Windows) > 0` ise `r.Providers[i].Windows = prev.Windows` yap.
  - Fallback durumunda `r.Providers[i].Plan == ""` ise `prev.Plan`'ı da koru.
  - Her koşulda `r.Providers[i].Windows == nil` ise `[]quota.Window{}` ata ki JSON'a asla `null` çıkmasın.
- [x] `app/Packages/UsageKit/Sources/UsageCore/Events.swift` (satır 52–60):
  - `QuotaReport.Provider` için özel `init(from:)` yazarak `windows` alanını `decodeIfPresent([Window].self, forKey: .windows) ?? []` ile savunmacı çöz.
- [x] Testler:
  - `core/internal/engine/quotas_test.go` (veya `watch_test.go`): non-`ok` sağlayıcıda `"windows":[]` çıkışı ve fallback `Plan` koruması doğrula.
  - `app/Packages/UsageKit/Tests/UsageCoreTests/EventTests.swift`: `"windows": null` içeren quota JSON'un hatasız çözüldüğünü test et.

### 3.2 `ledger.gob` `nil` Map Panik Koruması
- [x] `core/internal/ledger/ledger.go` (satır 88–106):
  - `repairMaps(l *Ledger)` yardımcısı ekle ve `Load()` dönüşünden önce çağır:
    - `Files`, `Seen`, `Days`, `Sources` nil ise boş map ata.
    - `Days` içindeki her `Day` için `Providers == nil` ise başlat.
    - Her `ProviderDay` için `Models == nil` ve `Sessions == nil` ise başlat.
- [x] Test (`core/internal/ledger/ledger_test.go`):
  - Yalnız `user` eventi içeren (boş `Models` / boş `Seen`) defteri `Save` → `Load` edip ardından yeni `assistant` kaydı `Apply` eden regresyon testi ekle.

### 3.3 Antigravity Aktif Süre (`active_s`) Deterministik Sıralama
- [x] `core/internal/sources/antigravity/antigravity.go` (satır 85–100):
  - `res.Events` oluşturulduktan sonra `sort.Slice(res.Events, ...)` ile `At` (eşitse `Session`) artan sıraya diz.
- [x] Test (`core/internal/sources/antigravity/antigravity_test.go`):
  - Çoklu step'li örnekte `res.Events`'in kronolojik sırada olduğunu ve `ledger.Apply` sonrası `active_s`'in tekrarlanan çalıştırmalarda deterministik ve doğru hesaplandığını doğrula.

### 3.4 Claude Streaming Ara Chunk'ların Final `output_tokens`'ı Kilitlemesi + Negatif Clamp
- [x] `core/internal/sources/claude/claude.go` (satır 159–165):
  - `if m.StopReason == nil { return sources.Record{}, false }` yaparak tamamlanmamış ara streaming satırlarını `Records`'a alma (`res.Events` satır 140'ta hâlâ eklendiği için canlı `"working"` ve `active_s` kesintisiz çalışır).
  - Satır 164'ü `oneHour = min(max(u.CacheCreation.OneHour, 0), max(u.CacheCreate, 0))` yap.
- [x] Test (`core/internal/sources/claude/claude_test.go`):
  - Aynı `(msg_id, req_id)` ile önce `stop_reason: null` (`cache_read: 5000, output: 3`) sonra `stop_reason: "end_turn"` (`cache_read: 5000, output: 420`) gelen senaryoyu ekleyip final `420` output token'ın sayıldığını doğrula.

### Faz 3 Doğrulama
```bash
cd core && gofmt -l . && go vet ./... && go test -race ./...
cd app/Packages/UsageKit && swift test
```

---

## Faz 4 — `core/` Orta Düzeltmeler (`--disable`/`--offline`, Engelleme/Zamanlama, Parser Kenar Durumları)

### 4.1 `--disable` ve `--offline` Tutarlılığı
- [x] `core/internal/report/report.go` & `core/internal/engine/engine.go`:
  - `report.Build` içine `disabled map[string]bool` (veya `Options`) parametresi ekle (`engine.go`'dan geçir).
  - `Build`, `daily()` ve `coverage()` içinde `disabled[pid]` olan sağlayıcıyı atla; böylece devre dışı sağlayıcının geçmiş ledger verisi `periods`, `by_provider`, `by_project`, `daily` ve `coverage.unpriced_models`'dan gizlenir (`coverage.sources[pid] = "disabled"` kalır).
- [x] `core/cmd/usageai-core/main.go` (satır 76–102):
  - `--quotas` etkinse `opt.QuotaFetchers` yalnız `Disabled` olmayan sağlayıcıları içersin; `*offline` etkinse `opt.QuotaFetchers = nil` olsun.
  - `quota` alt komutunda da `fs.Parse(args)` çalıştır (`--disable`, `--offline`, `--help` desteklensin).
- [x] Testler: `core/cmd/usageai-core/main_test.go` ve `core/internal/report/report_test.go` ile disabled sağlayıcının rapordan düştüğünü ve `--offline`/`--disable` ile quota fetcher'ların filtrelendiğini doğrula.

### 4.2 Core Engelleme ve Zamanlama Düzeltmeleri
- [x] `core/internal/quota/claude.go` (satır 36–39):
  - `FromSystem(ctx context.Context)` olarak güncelle; `/usr/bin/security` çağrısını `context.WithTimeout(ctx, 5*time.Second)` + `exec.CommandContext(tctx, ...)` ile çalıştır.
- [x] `core/internal/engine/engine.go` (satır 78–96) & `core/internal/engine/watch.go` (satır 110–118):
  - `loadPrices(ctx context.Context)` ve `loadRates(ctx context.Context)` `context.Background()` yerine `ctx` alsın.
  - `Watch` döngüsünde 6 saatlik fiyat/FX yenilemesi ana `Watch` goroutine'ini bloklamasın: `refreshing bool` guard ile tek arka plan goroutine başlatıp sonucu `refreshCh` kanalıyla ana `select` döngüsüne ilet; `ctx` iptal olunca beklemeden çık.
- [x] `core/internal/engine/watch.go` (satır 181–208):
  - Antigravity `wholeReadMin` beklemesi dolduğunda (`grew == false && fs.pending == true`), `tracker.Grew` çağrılmadan önce: eğer `grew == false` ise yalnız `res.TurnEnd` yeni bir bitiş bildiriyorsa veya `lastEvent` son `fs.lastRead`'den yeniyse ve `now.Sub(lastEvent) <= live.WorkingFor` ise tracker'a ilet; eski/bayat büyüme yüzünden idle oturumun hayalet `"working"`'e sıçramasını engelle.
- [x] Testler: `core/internal/engine/watch_test.go` & `core/internal/quota/quota_test.go`.

### 4.3 Parser Kenar Durumları
- [x] `core/internal/sources/codex/codex.go` (satır 141–180, 195–198):
  - Fast-path kontrolüne `!bytes.Contains(raw, markDone)` ekle ki `task_complete` satırları metin içi anahtar kelime çakışmasından etkilenmeden JSON unmarshal yoluna girsin.
  - `switch` içine `case l.Type == "event_msg" && p.Type == "task_complete": res.TurnEnd = at` ekle.
  - `state` içine `HasTotal bool` ekle: `if total != nil { if st.HasTotal && total.Total == st.Total { return ..., false }; st.Total = total.Total; st.HasTotal = true }` (ilk kayıt `total.Total == 0` olsa da düşmez).
- [x] `core/internal/sources/gemini/gemini.go` (satır 129–162):
  - `m.ID == ""` ise fallback dedup anahtarı üret: `sources.Key(model.Gemini, session, m.Timestamp, m.Model, strconv.FormatInt(in, 10), strconv.FormatInt(out, 10))`.
  - JSON parse sonrası `m.Timestamp == ""` (non-message `$set`/patch satırları) ise `res.Skipped++` artırmadan sessizce dön (yalnız bozuk timestamp string'leri `Skipped++` sayılsın).
- [x] `core/internal/scan/scan.go` (satır 52, 79–81) + `claude.go:148`, `codex.go:187`, `gemini.go:139`:
  - `EachLine` hata döndürdüğünde (`err != nil`) `res.Cursor.Size` ve `res.Cursor.ModTime` değerlerini `info.Size()`/`info.ModTime()` olarak sabitleme; yalnız `offset` ilerlesin (`Size: -1, ModTime: time.Time{}`) ki sonraki taramada okunamayan kuyruk yeniden denenebilsin.
- [x] Testler: `codex_test.go`, `gemini_test.go`, `claude_test.go`, `scan_test.go`.

### Faz 4 Doğrulama
```bash
cd core && gofmt -l . && go vet ./... && go test -race ./...
```

---

## Faz 5 — macOS (`app/`) Kritik & Orta Düzeltmeler

- [x] **5.1 `CoreClient` buffer/yarış & çift `--rescan` önleme** (`app/Packages/UsageKit/Sources/UsageCore/CoreClient.swift:26-96`, `app/App/Sources/AppDelegate.swift:98-100`):
  - `start(flags: [String], oneShot: [String] = [])` imzası ekle: kalıcı `self.arguments = flags`, yalnız ilk `launch(extra: oneShot)` çağrısında `oneShot` eklenir; crash-restart `launch(extra: [])` ile çalışır.
  - `restartTask: Task<Void, Never>?` sakla; `start()` ve `stop()` başında `restartTask?.cancel()`, `restartTask = nil` ve `start()` içinde `restartDelay = 1` sıfırla.
  - `stop()` ve `launch()` başında `buffer.removeAll(keepingCapacity: false)`, mevcut `outPipe?.fileHandleForReading.readabilityHandler = nil` ve `stdinPipe = nil` temizliği yap.
  - `readabilityHandler` içinde `chunk.isEmpty` (EOF) geldiğinde `fh.readabilityHandler = nil` yap; `consume(_:from:)` çağrısında `guard proc === self.process` kontrolü koy.
  - `try p.run()` catch bloğunda `out.fileHandleForReading.readabilityHandler = nil` ve `process = nil`, `stdinPipe = nil`, `outPipe = nil` temizle.
  - `AppDelegate.rescan()` içinde `core?.start(flags: prefs.coreFlags, oneShot: ["--rescan"])` çağır.
- [x] **5.2 `"All"` sekmesi abonelik çarpanı** (`app/Packages/UsageKit/Sources/UsageCore/Chart.swift:104-121`, `app/Packages/UsageKit/Sources/UsageUI/PanelView.swift:77-78`):
  - `subscriptionFee(monthly:periodStart:fallbackStart:today:)` — `periodStart` nil (`"all"`) ise `fallbackStart` (`store.snapshot?.daily.first?.date`) kullanılır; o da yoksa `today`.
  - `SnapshotTests.swift` içine `periodStart: nil, fallbackStart: "2026-01-01"` testi ekle.
- [x] **5.3 `BudgetWatcher` ilk bildirim düşmesi** (`app/App/Sources/BudgetWatcher.swift:35-53, 70-74`):
  - `alert(...)` doğrudan senkron stamp yazıp `add(request)` çağırmak yerine `UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])` sonucunu async `Task` içinde bekle; yalnız `granted == true` ise bildirimi ekleyip `defaults.set(stamp, forKey: key)` yaz. Paralel çift gönderimi önlemek için bellek içi `inFlight: Set<String>` kullan.
- [x] **5.4 `StatusItemController.openPanel()` `outsideClickMonitor` sızıntısı** (`app/App/Sources/StatusItemController.swift:153-162`):
  - `guard !panel.isVisible else { return }` ekle ve yeni monitor kurmadan önce mevcut `outsideClickMonitor` varsa `NSEvent.removeMonitor` ile temizle.
- [x] **5.5 `Exporter` asenkron JSON dışa aktarımı + hata bildirimi + `--disable`** (`app/App/Sources/Exporter.swift:16, 35-46`, `AppDelegate.swift`):
  - `exportJSON(coreURL:flags:)` `NSSavePanel` onayından sonra `Process` çalıştırmayı `Task.detached` içinde yapsın; `--disable` bayraklarını geçirsin (`["json", "--offline"] + disableFlags`); non-zero çıkış veya boş veri durumunda 0 byte yazmadan ana iş parçacığında `NSAlert` göstersin.
- [x] **5.6 `UpdateCheck` host doğrulaması** (`app/Packages/UsageKit/Sources/UsageCore/UpdateCheck.swift:40-44`, `UpdateCheckTests.swift`):
  - `isAllowedURL(_ url: URL) -> Bool` ekle (`scheme == "https"` ve `host?.lowercased()` yalnız `github.com`, `objects.githubusercontent.com`, `release-assets.githubusercontent.com`).
  - `UpdateCheckTests.swift` içine sahte HTTPS host reddi (`https://evil.example/app.dmg`) testi ekle.

### Faz 5 Doğrulama
```bash
cd app/Packages/UsageKit && swift test
cd app && swiftlint lint --strict
python3 scripts/l10n.py --check
cd app && xcodegen generate && xcodebuild -project UsageAIBar.xcodeproj -scheme UsageAIBar -configuration Debug -derivedDataPath build/DerivedData -quiet build
```

---

## Faz 6 — Linux (`linux/`) Kritik & Orta Düzeltmeler + Paketleme

- [x] **6.1 `CoreProcess` güvenli kapanış, çift `--rescan` ve exit kodu** (`linux/usageai_bar/core.py:45-113`, `linux/usageai_bar/ui/app.py:122-126, 328`):
  - `start(flags, one_shot=())`: `_flags = list(flags)` sakla, yalnız ilk `_launch(extra=one_shot)` çağrısında ekle; bekleyen `_retry_id` varsa `GLib.source_remove` ile iptal et ve `_delay = 1` sıfırla.
  - `stop()`: `_retry_id` iptal et; `stdin` kapat (`--exit-on-eof`), hemen `force_exit()` çağırma! Kısa zarif kapanış beklemesi / `SIGTERM` sonrası yalnızca hâlâ canlıysa `force_exit()` kullan.
  - `_exited()`: `proc.get_if_exited()` kontrolü ekle; sinyalle öldüyse `proc.get_term_sig()` raporla.
  - `app.py` içinde `rescan` için `self.core.start(flags, one_shot=["--rescan"])` kullan.
- [x] **6.2 D-Bus SNI hata koruması ve `--background` yarışı** (`linux/usageai_bar/tray/sni.py:113-189`, `linux/usageai_bar/ui/app.py:90-113, 342`):
  - `Gio.bus_get_sync` ve `register_object` çağrılarını `try/except GLib.Error` ile sar (oturum bus'ı yoksa çökmesin, `available = False` kalsın).
  - `_cancellable = Gio.Cancellable()` tut; `stop()` çağrısında `cancel()` et.
  - `_emit()` içinde `if not self._bus or self._bus.is_closed(): return` + `try/except GLib.Error`.
  - Asenkron SNI kaydı tamamlandığında (başarılı veya başarısız) `on_ready(available: bool)` callback'i tetikle.
  - `--background` ile başlatıldığında `do_activate()` pencereyi hemen açmak yerine SNI `on_ready` (veya maks `1.5 sn` fallback timeout) sonucunu beklesin: `available == True` ise gizli kal (`_hold(True)`), `False` ise pencereyi aç.
  - `WelcomeWindow` açıksa `tray.on_available` geldiğinde tepsi durum banner'ını güncelle.
- [x] **6.3 Python 3.10 RFC3339 uyumluluğu** (`linux/usageai_bar/model.py:127, 197-198, 217`, `linux/tests/test_model.py`):
  - `_parse_ts(raw: str) -> datetime` yardımcısı yaz: sondaki `Z` → `+00:00` çevir, 6 haneden uzun nanosaniye kesrini 6 haneye kırp, sonra `datetime.fromisoformat()` çağır.
  - `test_model.py` içine nanosaniyeli `Z` timestamp (`2026-12-03T15:00:00.123456789Z`) testi ekle.
- [x] **6.4 Tepsisiz animasyon & gizli pencere CPU tasarrufu** (`linux/usageai_bar/ui/app.py:147-153, 265-282`):
  - `_update_animation()`: `self.tray and self.tray.available` değilse ve `theme.reduce_motion()` açıksa sprite animasyonunu başlatma.
  - `on_event()`: `if self.window and self.window.get_visible(): self.window.refresh()`; aksi hâlde `_window_dirty = True` işaretle ve `show_window()` açılırken tek sefer `refresh()` çağır.
- [x] **6.5 `"All"` abonelik çarpanı & `update_check.py` host doğrulaması** (`linux/usageai_bar/fmt.py:126-131`, `linux/usageai_bar/ui/window.py:178-183`, `linux/usageai_bar/update_check.py:62-69`, `linux/tests/test_logic.py`):
  - `subscription_fee(..., fallback_start=s.daily[0].date if s.daily else None)` ekle.
  - `update_check.py`: `urllib.parse.urlparse` ile `scheme == "https"` ve `hostname in {"github.com", "objects.githubusercontent.com", "release-assets.githubusercontent.com"}` doğrula.
  - `test_logic.py` içine `"all"` abonelik ücreti ve sahte HTTPS host reddi testlerini ekle.
- [x] **6.6 Linux Docker paketleme düzeltmeleri**:
  - `linux/packaging/arch/Dockerfile:3, 7`: `ARG VERSION=0.3.0` (veya yeni sürüm) ve satır 3 yorumunu `docs/arch/` yap.
  - `linux/packaging/Dockerfile:31`: `ARG TARGETARCH` ekleyip `ENV USAGEAI_CORE=/core-bin/usageai-core-linux-${TARGETARCH}` yap.

### Faz 6 Doğrulama
```bash
cd linux && python3 -m unittest discover -s tests
```

---

## Faz 7 — Windows (`windows/`) & Site (`site/`) Kritik & Orta Düzeltmeler

- [x] **7.1 Windows `State()` eşzamanlı map crash düzeltmesi** (`windows/app.go:83-93`, `windows/app_test.go`):
  - `stateLocked()` içinde `maps.Clone(a.problems)`, `slices.Clone(a.sessions)`, `slices.Clone(a.prefs.Disabled)`, `maps.Clone(a.prefs.Subscriptions)`, `maps.Clone(a.prefs.ManualRates)` ile derin kopya döndür.
  - `app_test.go` içine `go test -race` altında paralel `State()` + `coreEvent()` yarış testi ekle.
- [x] **7.2 Windows `core.start()` serileştirme & `budgetWatcher` mutex güvenliği** (`windows/core.go:96-107`, `windows/budget.go:35, 61-63`):
  - `core` struct'ına `opMu sync.Mutex` ekleyip `start()` ve `stop()` yaşam döngülerini baştan sona serileştir.
  - `budgetWatcher` içine `mu sync.Mutex` ekle.
- [x] **7.3 Windows `drawIcon()` sıra güvenliği** (`windows/tray.go:131-166`):
  - `a.drawMu sync.Mutex` ekleyerek PNG render + `SetIcon`/`SetDarkModeIcon` çağrılarını sırala; eski aktif karenin yeni idle karenin üstüne yazmasını engelle.
- [x] **7.4 Windows `update.go` host doğrulaması** (`windows/update.go:86-91`, `windows/app_test.go`):
  - `net/url.Parse` ile `https` + izinli GitHub host kontrolü ekle + `app_test.go` testi.
- [x] **7.5 Windows Ayarlar odak kaybı & `"All"` sekmesi abonelik çarpanı** (`windows/frontend/app.js:203-208, 229, 542-548, 608, 762-771`):
  - `subscriptionFee(monthly, p.start, fallbackStart)` — `p.start` null ise `S.snapshot.daily[0]?.date` kullan.
  - `apply(st, fromSettings)` içinde `view === "settings"` iken `document.activeElement` ayarlar paneli içindeki bir `<input>`/`<select>` ise DOM'u `replaceChildren` ile yeniden çizme (sadece state güncelle, odak kaybolmasın).
  - `EUR`/`TRY` değişiminde (mock/tour modu dahil) kur satırlarının görünmesi için currency değişikliğinde `renderSettings(false)` tetiklensin; satır 770'teki mükerrer dal temizlensin.
  - `node site/scripts/sync-tour.mjs` çalıştırarak `site/public/tour/` dosyalarını eşitle.
- [x] **7.6 Site Nginx güvenlik başlıkları** (`site/deploy/nginx.conf:12-42`):
  - Nginx'te `location` içi `add_header` üst bloktaki başlıkları sildiği için tüm güvenlik başlıklarını (`X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`, `Permissions-Policy`, `Content-Security-Policy`) her `location` bloğuna tutarlı biçimde ekle (`always` ile).
  - `script-src` içinden gereksiz `'unsafe-inline'` ifadesini kaldır (tüm scriptler harici dosya).
- [x] **7.7 Site `InteractiveTour` boşta `rAF` ve ARIA/timer düzeltmeleri** (`site/src/components/InteractiveTour.tsx:98-131, 226-233`, `site/public/tour/tour-bridge.js:212-242`):
  - `InteractiveTour.tsx`: `tick()` yalnız `playing && visible && ready && !document.hidden` iken bir sonraki `requestAnimationFrame` çağrısını planlasın; `jump()` çağrıldığında `elapsedRef.current = 0` sıfırlasın; `role="radio"` düğmelerinden geçersiz `aria-pressed` niteliğini kaldır.
  - `tour-bridge.js`: `drawBit()` sonsuz 60 FPS `rAF` yerine yalnız `working || hopping` iken ve `prefers-reduced-motion: reduce` kapalıyken `rAF` planlasın; boşta tek kare çizip dursun.

### Faz 7 Doğrulama
```bash
cd windows && gofmt -l . && go vet ./... && go test -race ./... && GOOS=windows go vet ./...
node site/scripts/sync-tour.mjs --check
cd site && npm run build
```

---

## Faz 8 — Tam Doğrulama & Yerel Mac Canlı Testi

### Toplu Kontrol Komutları
```bash
cd core && gofmt -l . && go vet ./... && go test -race ./...
cd app/Packages/UsageKit && swift test && cd ../.. && swiftlint lint --strict
python3 scripts/l10n.py --check
cd linux && python3 -m unittest discover -s tests
cd windows && gofmt -l . && go vet ./... && go test -race ./... && GOOS=windows go vet ./...
node site/scripts/sync-tour.mjs --check && cd site && npm run build
cd app && xcodegen generate && xcodebuild -project UsageAIBar.xcodeproj -scheme UsageAIBar -configuration Release -derivedDataPath build/DerivedData -quiet build
```

### Canlı Göz Testi Kontrol Listesi (Mac)
- [ ] Menü çubuğunda `Unicode` ve `Spark` animasyonları + renk modu (sağlayıcı / monokrom).
- [ ] Claude/Codex çalışırken menü çubuğunda durum yazısı + süre sayacı; oturum bitince normal `$10,60` görünümüne dönüş ve boşta `%0` CPU.
- [ ] Ayarlar → Panel → Abonelik limitleri açıkken (bir sağlayıcı eksik olsa bile) Claude/Codex kotalarının macOS'ta görünmesi.
- [ ] `"All"` sekmesinde abonelik değeri çarpanının gerçek gün sayısıyla uyumlu olması.
- [ ] `git status` kontrolü; `git commit`, `git push` ve `scripts/site-deploy.sh` yalnız Kutluhan'ın açık onayıyla çalıştırılır.
