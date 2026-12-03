# UsageAI-Bar: Ana Plan

> Menü çubuğunda (macOS) ve üst panel/tepside (Linux) duran, Claude Code, Codex ve Antigravity'de
> **ne kadar token harcadığını, API'yle ödesen kaç dolar tutacağını ve ne kadar vakit geçirdiğini**
> Bugün / Hafta / Ay / Yıl / Tümü olarak gösteren minimal uygulama. AI çalışırken menü çubuğunda
> küçük bir piksel karakter yürür.
>
> Tasarım dili: Pulse (koyu buzlu cam panel, kutucuklar, `monospacedDigit`, prosedürel sprite).
> Durum: **v0.1.0 yayında, tüm fazlar bitti** (2026-12-03): macOS uygulaması (evrensel DMG), Linux
> uygulaması (`.deb`, amd64 + arm64), README ve GitHub sürümü tamam.
> Gerçek log'larda (1.598 dosya) `watch`: 25 MB RSS, aktif oturum yazarken CPU ~%0,45.

---

## 0. Kısa özet

| | |
|---|---|
| Ne gösterir | API karşılığı $ · token · aktif süre · oturum sayısı; sağlayıcı payları; küçük günlük grafik |
| Nereden okur | Yalnız yerel dosyalar: `~/.claude/projects`, `~/.codex/sessions`, `~/.gemini/antigravity*/conversations` |
| Ağ | Yok. Tek istisna: günde bir `models.dev` fiyat kataloğu (Ayarlar'dan kapatılabilir, gömülü yedek var) |
| Animasyon | Kendi piksel karakterimiz; herhangi bir AI çalışırken yürür, bitince zıplar (isteğe bağlı ses) |
| Platform | macOS 26 (SwiftUI) + Linux (GTK 4 / libadwaita, SNI tepsi) |
| Çekirdek | Tek Go ikilisi `usageai-core`: ayrıştırma, fiyat, birikim, canlı etkinlik. İki uygulama da onu kullanır |

---

## 1. Araştırma özeti (kararların dayanağı)

### 1.1 CodexBar (`/Volumes/ProjectClaude/CodexBar`, MIT, v0.85)
- `Usage & Spend` verisini **yerel log'lardan** hesaplıyor (`Vendored/CostUsage/`, ~24 bin satır Swift).
- Claude: `~/.claude/projects/**/*.jsonl`, satırda `"usage"` varsa `message.usage` içinden
  `input_tokens`, `output_tokens`, `cache_creation_input_tokens`, `cache_read_input_tokens`
  (+ `cache_creation.ephemeral_1h_input_tokens`, 1 saatlik önbellek 2× fiyat).
  Tekilleştirme anahtarı: `message.id + requestId` (devam ettirilen oturumlar aynı mesajı kopyalıyor).
  `stop_reason: null` + çıktı 0 olan yarım kayıtlar sayılmıyor.
- Codex: `$CODEX_HOME/sessions` + `archived_sessions`, `payload.type == "token_count"` olayları
  (`total_token_usage` kümülatif, `last_token_usage` adım), model `turn_context`'ten.
  **Bu makinede eski oturumlar `.jsonl.zst` (zstd) olarak sıkıştırılmış** (67 zst + 1 açık jsonl).
- Fiyat: gömülü tablo + `https://models.dev/api.json` (USD / 1M token). `claude-opus-5-5` gömülü
  tabloda yok, models.dev'den geliyor → biz de aynı yolu izleyeceğiz.
- CodexBar "ömür boyu" demiyor, "mevcut yerel log'lar" diyor (log silinebilir). Biz de
  **Tümü = mevcut log'lar** diyeceğiz, ve ileride silinen günleri korumak için kendi birikim
  dosyamızı tutacağız (bkz. 4.3).
- Neden CodexBar yetmiyor: 40+ sağlayıcı, kota, OAuth, çerez, oturum müfettişi… Kutluhan'ın
  istediği yalnız **Overview kartı**.

### 1.2 Antigravity yerel verisi
- `~/.gemini/antigravity/conversations/*.db` (189 dosya), ayrıca `antigravity-cli`, `antigravity-ide`.
- SQLite; token bilgisi `gen_metadata(idx, data BLOB)` tablosunda **protobuf**.
- ccusage (`ccusage antigravity daily`) ve CodexBar (`AntigravityProtoReader.swift`) bunu okuyor:
  girdi / önbellek okuma / önbellek yazma / çıktı / düşünme ayrı; modelsiz devam satırı bir önceki
  modeli alıyor; tekilleştirme response/message ID ile. Alan numaralarını bu iki MIT kaynaktan alacağız.
- Gemini CLI (`~/.gemini/tmp`) bu makinede neredeyse boş (8 KB); destek ucuz, eklenir ama gizli başlar.

### 1.3 claude-status-bar (yengeçli uygulama, m1ckc3s, MIT, v0.4.5)
- Claude Code **hook**'larını `~/.claude/settings.json`'a ekliyor, uygulama hook çıktısını yokluyor;
  oturum başlayınca açılıp hepsi bitince kapanıyor. Yalnız Claude.
- Piksel yengeç Anthropic'in "Clawd" maskotu → **kopyalamıyoruz**, kendi karakterimizi çiziyoruz.
- Bizim farkımız: hook kurmadan, üç aracın log dosyalarının canlı yazılmasından etkinliği
  çıkarıyoruz (bkz. 4.4). Hook isteğe bağlı "hassas mod" olarak sonraya kalabilir.

### 1.4 Diğerleri (fikir için tarandı)
ccusage (en olgun CLI, Antigravity dahil 20 kaynak), tokscale, splitrail, codeburn, token-monitor
(Electron), ai-usagebar (waybar), Claudit, PromptJuice. Hiçbiri "Pulse sadeliğinde, macOS + Linux
yerli uygulama, harcama + süre + animasyon" üçlüsünü birlikte vermiyor.

### 1.5 Bu makinede ölçülen
| Kaynak | Boyut | Dosya | Modeller |
|---|---|---|---|
| Claude | 1,7 GB | 835 jsonl / 32 proje | opus-5-5 (52k), sonnet-5-5 (10k), fable-5-2, haiku-5-5 |
| Codex | 153 MB | 67 zst + 1 jsonl | gpt-6-luna |
| Antigravity | — | 189 db | (ayrıştırınca görülecek) |

1,7 GB her açılışta baştan taranamaz → **artımlı imleç + önbellek şart** (4.3).

---

## 2. Mimari

```
┌──────────────── usageai-core (Go, tek ikili) ─────────────────┐
│ sources/claude     ~/.claude/projects/**/*.jsonl               │
│ sources/codex      ~/.codex/sessions/**/*.jsonl(.zst)          │
│ sources/antigravity ~/.gemini/antigravity*/conversations/*.db  │
│ pricing            gömülü katalog + models.dev (günde 1)       │
│ ledger             gün × sağlayıcı × model birikimi + imleçler │
│ activity           1 sn'lik sıcak dosya yoklaması → oturumlar  │
│                                                                │
│ Komutlar:                                                      │
│   usageai-core watch     → stdout'a NDJSON (snapshot/activity) │
│   usageai-core summary   → terminalde renkli özet tablo        │
│   usageai-core json      → tek seferlik snapshot (test, betik) │
└───────────────┬───────────────────────────────┬───────────────┘
                │ alt süreç, NDJSON             │ alt süreç, NDJSON
┌───────────────▼──────────────┐  ┌─────────────▼────────────────┐
│ UsageAI-Bar.app (macOS 26)   │  │ usageai-bar (Linux)           │
│ SwiftUI + AppKit NSStatusItem│  │ Python · GTK 4 / libadwaita   │
│ animasyonlu sprite + panel   │  │ SNI tepsi (Pulse'tan sni.py)  │
└──────────────────────────────┘  └──────────────────────────────┘
```

**Neden bu yol:**
- **Tek ayrıştırıcı.** Claude/Codex/Antigravity biçimleri ve fiyat hesabı bir kez yazılır, bir kez
  test edilir. Swift ve Python'da iki kopya olsa sayılar platformlar arasında kayardı.
- **Go**: Pulse ajanıyla aynı dil, tek statik ikili, macOS arm64 + Linux amd64/arm64 çapraz derleme.
  Bağımlılık yalnız ikisi: `github.com/klauspost/compress/zstd` (Codex `.zst`) ve
  `modernc.org/sqlite` (saf Go, CGO yok; Antigravity). Protobuf elle çözülür (kütüphane yok).
- **Uygulamalar ince**: yalnız çizer. `watch` alt süreci çökerse uygulama üstel geri çekilmeyle
  yeniden başlatır.
- **Sunucu yok, port yok, internet yok.** Pulse'taki ajan/tünel yapısına gerek yok; her şey makinede.

### 2.1 NDJSON sözleşmesi (`docs/API.md`'de tam şema)
```jsonc
{"type":"snapshot","v":1,"generated_at":"…","currency":"USD",
 "periods":{"today":{…},"week":{…},"month":{…},"year":{…},"all":{…}},
 "daily":[{"date":"2026-12-02","claude":{"cost":107.98,"tokens":245000000,"active_s":20100},…}],
 "coverage":{"unpriced_models":["…"],"sources":{"claude":"ok","codex":"ok","antigravity":"partial"}}}
{"type":"activity","sessions":[{"provider":"claude","project":"Neural-Vault","state":"working",
  "started_at":"…","last_event_at":"…"}]}
{"type":"done","provider":"claude","project":"Neural-Vault"}   // tur bitti → zıpla / ses
```
Dönem nesnesi: `cost`, `tokens{input,output,cache_read,cache_write,reasoning,total}`,
`active_s`, `sessions`, `by_provider[{id,cost,tokens,active_s,share,top_model}]`.
Şema değişirse `core/internal/model`, `app/…/Snapshot.swift`, `linux/usageai_bar/model.py`,
`docs/API.md` birlikte değişir; kırıcı değişiklikte `v` artar (Pulse kuralı).

---

## 3. Ekranda ne görünecek

### 3.1 Menü çubuğu
`[karakter] $12,40` → karakter + isteğe bağlı kısa metin (Ayarlar: yok / bugünkü $ / bu hafta $ /
bugünkü token). Karakter **boştayken duruyor** (zamanlayıcı yok, CPU ~0), bir AI yazmaya başlayınca
yürüyor. Aynı anda birden çok oturum varsa hızlanıyor; rengi en son yazan sağlayıcının rengi.
Tur bitince küçük bir zıplama + (açıksa) kısa ses.

### 3.2 Panel (tıklayınca, ~340 pt, Pulse'un koyu camı)
```
╭────────────────────────────────────────╮
│  Bugün  Hafta  [ Ay ]  Yıl  Tümü        │
│                                          │
│  ~$1.523                API karşılığı    │
│  3,9 Mr token · 61 sa 20 dk · 214 oturum │
│  ▁▂▅▃▁▆█▃▂▅▇▂▁▃▅█▆▂▁▂▅▃▇█▅▃▂▁▃▅          │
│                                          │
│  ● Claude        $1.498  3,8 Mr  58 sa   │
│  ━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━ 98%  │
│  ● Codex           $0,09  5,5 Mn   2 sa  │
│  ● Antigravity    $24,90   12 Mn   1 sa  │
│                                          │
│  Abonelik $220/ay → 6,9× değer aldın     │
│  ▸ Şu an: Claude · Neural-Vault · 11 dk  │
│ ──────────────────────────────────────── │
│  ⟳ 12 sn önce              Ayarlar   Çık │
╰────────────────────────────────────────╯
```
- Grafik: Hafta/Ay → günlük çubuk, Yıl → aylık, Tümü → aylık; çubuk sağlayıcı renkleriyle yığılı.
  Çubuğa gelince o günün tutarı.
- "Abonelik → değer" satırı yalnız Ayarlar'a abonelik ücreti girilmişse görünür (aylık ücretin
  dönem uzunluğuna orantısı ile API karşılığı kıyası).
- "Şu an" satırı yalnız çalışan oturum varken.
- Sayılar `~` ile: "liste fiyatından tahmin, fatura değil" (dipnot ipucu).
- Renkler: Claude kil `#D97757`, Codex mavi-mor `#7A8CFF`, Antigravity yeşil `#5FBF7A`;
  zemin Pulse'un koyu camı (mavi yerine nötr-sıcak kömür tonlu).

### 3.3 Terminal
`usageai-core summary` (veya Linux'ta `usageai summary`): aynı beş dönemin renkli tablosu.
Uygulama açmadan terminalden bakmak için.

### 3.4 Ayarlar (tek pencere, iki sekme)
- **Genel**: menü çubuğu metni, varsayılan dönem, haftanın ilk günü (Pzt), girişte başlat,
  sağlayıcıları aç/kapa, models.dev güncellemesi aç/kapa, dil (TR/EN, sisteme uyar).
- **Karakter**: animasyon (Bit · Orbit · Nabız · Yok), renk (sağlayıcıya göre / sabit), tamamlanma
  sesi (kapalı / her tur / yalnız uzun turlar > 2 dk), canlı önizleme (Pulse'taki `SpritePreview`).
- **Abonelik**: Claude, ChatGPT, Google AI planının aylık ücreti ($) → değer satırı için.

---

## 4. Çekirdek ayrıntıları

### 4.1 Hesap kuralları
- **Maliyet** = Σ (input × p_in + output × p_out + cache_read × p_cr + cache_write_5m × p_cw +
  cache_write_1h × p_cw1h), model başına liste fiyatı. Uzun bağlam eşikli modellerde eşik fiyatı.
- **Token toplamı** = input + output + cache_read + cache_write (CodexBar ve ccusage ile aynı tanım).
- **Aktif süre** = aynı oturumdaki ardışık olaylar arası boşlukların ≤ 5 dk olanlarının toplamı
  (boşluk > 5 dk ise mola sayılır). Paralel oturumlar sağlayıcı içinde ayrı sayılır, "toplam"da
  çakışan aralıklar birleştirilir (duvar saati).
- **Dönemler** yerel saat diliminde: Bugün, Hafta (Pazartesi başlar), Ay (ayın 1'i), Yıl (1 Ocak), Tümü.
- Fiyatı bilinmeyen model → token sayılır, maliyet `null`, `coverage.unpriced_models`'e yazılır
  (sıfır diye gösterilmez).
- `<synthetic>` model ve yarım kayıtlar atlanır.

### 4.2 Fiyat
- `core/internal/pricing/catalog.json`: derleme anında `models.dev`'den alınan, yalnız Anthropic /
  OpenAI / Google modellerini içeren alt küme (gömülü).
- Çalışırken günde bir `models.dev/api.json` → `~/Library/Caches/UsageAI-Bar/pricing.json`
  (Linux `~/.cache/usageai-bar/`). Ağ yoksa gömülü katalog. Kapatılabilir.
- Model adı normalleştirme: tarih soneki (`-20251001`), nokta/tire (`fable-5.2` ↔ `fable-5-2`),
  takma ad (`opus`, `sonnet` → o günkü varsayılan değil, "bilinmiyor" sayılır; uydurma yok).
- Gömülü fiyatlar uygulama sırasında `claude-api` skill'i ve models.dev ile doğrulanır.

### 4.3 Birikim ve önbellek (`ledger`)
- Konum: `~/Library/Application Support/UsageAI-Bar/ledger.gob` (Linux `~/.local/share/usageai-bar/`).
  **Karar (Faz 1):** SQLite yerine tek gob dosyası, atomik yazım (geçici dosya + rename). Veri küçük
  (~400 KB), sorgu yok, bağımlılık gereksiz; bozulursa ya da sürüm değişirse yeniden taranır.
- İçerik: dosya imleçleri (boyut, mtime, offset, son olay), `Seen` (64 bit kayıt anahtarı),
  gün → sağlayıcı → `model#kova` token toplamları, aktif dakika bit haritası (1.440 bit/gün),
  oturum kimlikleri. **Fiyat saklanmaz**: maliyet rapor anında güncel katalogla hesaplanır; istek
  başına bağlam büyüklüğü kovası (100K/200K/272K) saklandığı için uzun bağlam fiyatı sonradan da doğru.
- Aktif süre: dakika bitleri; sağlayıcı içi oturumlar ve "toplam"da sağlayıcılar OR ile birleşir.
- İlk tarama arka planda, ilerleme yüzdesi panelde; sonra yalnız büyüyen dosyaların yeni satırları
  okunur. `.zst` dosyaları değişmez → bir kez okunur. Antigravity `.db` → `mtime` değişince o dosya
  yeniden okunur, `seen` sayesinde çift sayılmaz.
- **Log silinse de geçmiş kalır**: `daily` satırları silinmez (CodexBar'ın yapmadığı "kalıcı defter").
  Ayarlar'da "Defteri sıfırla ve yeniden tara" düğmesi.
- Hedef: ilk tarama 1,7 GB için < 60 sn, sonraki yenileme < 200 ms, boşta bellek < 40 MB.

### 4.4 Canlı etkinlik (`activity`)
- Sıcak küme: son 1 saatte değişmiş log dosyaları (30 sn'de bir dizin taraması ile güncellenir).
- Her 1 sn sıcak kümenin yalnız `size/mtime`'ı yoklanır (stat; dosya okuması yok).
- Dosya son 8 sn içinde büyüdüyse oturum **çalışıyor**. Yeni satırlar okunur:
  - Claude: son asistan mesajı `stop_reason == "end_turn"` ve ardından kullanıcı satırı yoksa → **bitti** (`done` olayı).
  - Codex: `task_complete` / `turn.completed` olayı → **bitti**.
  - Antigravity: `.db`/`-wal` 8 sn sessiz kalırsa → bitti (biçim olayı yok).
- Proje adı: Claude `cwd` alanı, Codex `turn_context.cwd`, Antigravity "Antigravity".
- Yeni token'lar bu sırada `ledger`'a da yazılır → panel sayıları da canlı artar.

---

## 5. Klasör yapısı

```
UsageAI-Bar/
├─ CLAUDE.md                 repo kuralları (Pulse kalıbı)
├─ README.md                 readme-tema (hero SVG + TR özet)
├─ LICENSE                   MIT
├─ core/                     Go 1.26+
│  ├─ cmd/usageai-core/      main: watch | summary | json
│  ├─ internal/model/        snapshot şeması
│  ├─ internal/sources/      claude/ codex/ antigravity/ gemini/
│  ├─ internal/pricing/      catalog.json, models.dev, normalleştirme
│  ├─ internal/ledger/       SQLite birikim + imleçler
│  ├─ internal/activity/     sıcak dosya yoklayıcı
│  ├─ internal/report/       dönem/aktif süre hesabı, terminal tablosu
│  └─ testdata/              anonimleştirilmiş gerçek örnek satırlar
├─ app/                      macOS (XcodeGen project.yml)
│  └─ Packages/UsageKit/     UsageCore (model, biçim) · UsageUI (panel, sprite, ayarlar)
├─ linux/                    Python GTK 4 / libadwaita
│  ├─ usageai_bar/           ui/, tray/sni.py (Pulse'tan), model.py, tr.json
│  └─ packaging/             Dockerfile → .deb (sunucuda derlenir)
├─ scripts/                  release-macos.sh, make-icon.swift, l10n.py, update-pricing.sh
└─ docs/                     PLAN.md, API.md, design/
```

---

## 6. Güvenlik ve gizlilik
- Log'lar **salt okunur** açılır (SQLite `mode=ro`, `immutable` yok, WAL'a dokunulmaz).
- Prompt/yanıt içeriği okunmaz, saklanmaz: yalnız `usage`, model, zaman, `cwd`, oturum kimliği.
- Hiçbir veri makineden çıkmaz. Tek ağ isteği `models.dev` (kapatılabilir).
- Claude `settings.json`'a dokunulmaz (hook yok). Kimlik dosyalarına (`oauth_creds.json`, `auth.json`) dokunulmaz.

---

## 7. Fazlar

Her faz sonunda: testler yeşil, kısa doğrulama raporu. Commit/push yalnız Kutluhan "commit at / push et" deyince.

### Faz 0: İskelet (yarım gün)
- `git init`, klasör yapısı, `CLAUDE.md`, MIT `LICENSE`, `.gitignore`, `docs/API.md` taslağı.
- GitHub'da `kutluhangil/UsageAI-Bar` reposu (görünürlük: Kutluhan'ın kararı).
- CI: Go test + vet, Swift test, Linux pytest (sunucuda Docker).

### Faz 1: Çekirdek, Claude
- Claude ayrıştırıcı + tekilleştirme + yarım kayıt filtresi; fiyat kataloğu + normalleştirme.
- `ledger` (imleç, `seen`, `daily`), dönem hesabı, aktif süre.
- `usageai-core summary` ve `json`.
- **Doğrulama:** son 30 gün Claude toplamı CodexBar'ın gösterdiğiyle (~$1.523, 3,9 Mr token)
  ±%2 içinde; fark varsa nedeni yazılır.

### Faz 2: Çekirdek, Codex + Antigravity (+ Gemini CLI)
- Codex: `.jsonl` + `.jsonl.zst`, `token_count` delta, `turn_context` modeli, arşiv klasörü.
- Antigravity: `gen_metadata` protobuf çözücü (alan numaraları CodexBar/ccusage'dan), model eşleme.
- Gemini CLI (`~/.gemini/tmp/*/chats`), varsayılan gizli.
- **Doğrulama:** Codex 30 gün ≈ CodexBar ($0,09 / 5,5 Mn); Antigravity tokenları `ccusage antigravity`
  ile kıyas (yalnız yerelde `npx`, veri gönderilmez).
- **Sonuç (2026-12-03):**
  - Codex: `token_count` olayları; aynı birikimli toplamla tekrar edenler atlanır. Oturum başında
    yalnız `total_tokens` dolu, girdi/çıktı 0 olan kayıtlar bağlam tahminidir, sayılmaz (faturalı
    istek değil). Anahtar oturum + birikimli toplam, böylece `.jsonl` → `.jsonl.zst` sıkıştırması
    çift saymaz. `turn_context` yoksa model `codex-unknown` (fiyatsız, tahmin edilmez).
  - Antigravity: yeni sürümde turun zamanı `gen_metadata`'da değil, `steps.metadata.1`'de;
    `gen_metadata` kökündeki 4. alan (adım UUID'si) `steps.metadata.12` ile birleşir (%100 eşleşme).
    Çıktı = output + reasoning (Gemini düşünmeyi çıktı olarak faturalar). WAL'lı canlı veritabanı
    için boyut/zaman `.db` + `-wal` toplamı (`sources.Stater`). Model eşleme `models.go`'da,
    kaynaklarıyla: efor ekleri, `-tiered`, `gemini-3.8-flash-n`, `gemini-flash-worker-agy`.
    `gemini-pro-orchestrator-g1-pro` bilinmiyor, fiyatsız bırakıldı.
  - Gemini CLI: biçim gemini-cli `chatRecordingTypes.ts`'ten; bu makinede kayıt yok (`missing`).
  - Bu makinede: Claude 5,7 Mr / $2.239, Antigravity 1,4 Mr / $449, Codex 8,8 Mn / $0,16.

### Faz 3: Canlı etkinlik + `watch`
- Sıcak dosya yoklayıcı, çalışıyor/bitti durumları, `done` olayı, NDJSON akışı.
- Performans testi: boşta CPU < %0,3, sıcak 3 oturumla < %1.

- **Sonuç (2026-12-03):** `internal/live` (working ≤ 8 sn büyüme, idle ≤ 10 dk, tur sonu
  işaretiyle `done`), `internal/engine` (defter + fiyat + kaynaklar, `Watch`). Sıcak dosyalar
  saniyede bir, soğuklar dakikada bir stat'lanır; yeni dosyalar 10 sn'de bir aranır; SQLite
  kaynakları en çok 15 sn'de bir yeniden okunur. Profil: CPU'nun tamamı stat/readdir çağrısı.

### Faz 4: macOS uygulaması, menü çubuğu + panel
- XcodeGen projesi, `usageai-core`'u paket içine gömme, alt süreç yönetimi.
- `NSStatusItem` + prosedürel sprite (Pulse `MenuBarSprites` kalıbı; zamanlayıcı yalnız etkinken).
- Panel: dönem seçici, büyük sayı, grafik, sağlayıcı satırları, "Şu an" satırı, alt şerit.
- Apple tasarım dili (`apple-design` skill), Liquid Glass.
- **Sonuç (2026-12-03):** `scripts/build-core.sh` Xcode derleme adımı olarak Go çekirdeğini
  `Contents/MacOS/usageai-core`'a derleyip imzalar; `CoreClient` onu `watch --exit-on-eof` ile
  başlatır (uygulama kapanınca stdin EOF ile o da kapanır, çökerse 2→60 sn artan gecikmeyle yeniden
  başlar). "Bit" 12×12 piksel robot (yürür, anteni yanıp söner, tur bitince zıplar; ayrıca Orbit ve
  Bars), zamanlayıcı yalnız çalışırken ve zıplarken 12 fps. Panel gerçek verilerle doğrulandı
  (bugün, 14 günlük yığılı grafik, sağlayıcı payı, "Şu an" satırı, fiyatsız model notu). Ayarlar
  penceresinin iskeleti de bu fazda yazıldı. UsageKit 13 test, swiftlint temiz.

### Faz 5: macOS, ayarlar + cila
- Ayarlar penceresi, abonelik değer satırı, tamamlanma sesi, girişte başlat (`SMAppService`).
- TR/EN `Localizable.xcstrings` (`L("…")` + `l10n.py`, Pulse kalıbı).
- Uygulama ikonu (`make-icon.swift`), `release-macos.sh --install` → `/Applications`, DMG.
- **Sonuç (2026-12-03):** Ayarlar dört sekme (Genel, Sağlayıcılar, Karakter + canlı önizleme,
  Abonelikler); sağlayıcı kapatma ve fiyat güncellemesi çekirdeği yeni bayraklarla yeniden başlatır,
  "Yeniden tara" `--rescan` gönderir. TR/EN: `scripts/l10n.py` iki katalog üretir (UsageUI 57,
  uygulama 5 anahtar; çeviriler `app/l10n/tr.json`, CI'de `--check`). İkon da prosedürel
  (`scripts/make-icon.swift`: kömür zemin, krem Bit, göğüste dört sağlayıcı rengi; macOS + Linux).
  `scripts/release-macos.sh` evrensel (arm64 + x86_64) Release, ad-hoc imza, DMG + sha256;
  `/Applications`'a kuruldu.

### Faz 6: Linux uygulaması
- GTK 4 / libadwaita pencere (panelin aynısı), Pulse'un `sni.py` tepsisi; animasyon
  `IconPixmap` güncellemesiyle (yalnız etkinken ~8 fps).
- Girişte başlat (`~/.config/autostart`), `tr.json` + test.
- `.deb` sunucunun Docker'ında derlenir (Pulse komutu), VMware Ubuntu'da göz testi.
- **Sonuç (2026-12-03):** `linux/usageai_bar`: `core.py` (`Gio.Subprocess` + stdin borusu, artan
  gecikmeyle yeniden başlatma), `tray/sni.py` (Pulse'tan) + `tray/sprites.py` (Bit/Yörünge/Çubuklar
  cairo portu, 22/44 px, yalnız çalışırken 8 fps), `ui/window.py` (panelin aynısı, hover'lı yığılı
  grafik), `ui/preferences.py` (dört sayfa), `config.py` (XDG JSON), `autostart.py`, `tr.json`.
  `linux/packaging/Dockerfile`: Go çekirdeği amd64 + arm64 derlenir, Ubuntu 24.04'te Xvfb altında
  15 test koşar, `usageai-bar_<sürüm>_{amd64,arm64}.deb` çıkar (çekirdek `/usr/lib/usageai-bar/`).
  Sunucuda (`docker --context macmini`) derlendi, uygulama Xvfb'de hatasız açıldı. Gerçek Ubuntu
  masaüstünde tepsi göz testi sırada.

### Faz 7: README + yayın
- `readme-tema` (animasyonlu hero SVG, İngilizce + TR özet), GitHub About/topic'ler.
- `v0.1.0` etiketi: DMG + `.deb` release.

**Sonuç (2026-12-03):** README (hero: masaüstünde log → çekirdek → menü çubuğu, Bit yürür, tur
bitince zıplar ve toplam artar), panel ekran görüntüsü `scripts/demo-logs.py`'nin uydurma
log'larından (kişisel veri yok). Ekran görüntüsünde bulunan "1 sessions" çoğul hatası düzeltildi
(xcstrings plural, Linux tekil anahtar). Bit çalışırken uygulama CPU'su %13–16 idi: her karede menü
metni/tooltip yeniden hesaplanıyor ve aynı kare yeniden çiziliyordu; asıl maliyet AppKit'in her
görüntü değişiminde menü çubuğu kopyalarını yeniden çizmesi. Metin yalnız veri değişince hesaplanıyor,
değişmeyen kare atlanıyor, anten yanıp sönmesi adımlarla hizalandı (döngü başına 8 → 4 poz):
çalışırken %4–5, boştayken %0. Linux'ta aynı poz D-Bus'a tekrar gönderilmiyor.
`v0.1.0`: DMG + sha256, iki `.deb`, dört çekirdek ikilisi (darwin/linux × arm64/amd64).

---

## 8. Kararlar (öneri, onayla değişebilir)
1. **Karakter**: "Bit", kendi çizdiğimiz 12×12 piksel küçük robot (anteni yanıp söner, yürür,
   bitince zıplar). Clawd ve marka logoları kullanılmaz; sağlayıcılar yalnız renk noktasıyla.
2. **Ad**: depo `UsageAI-Bar`, uygulama "UsageAI Bar", bundle `io.github.kutluhangil.UsageAIBar`.
3. **Lisans**: MIT (CodexBar ve ccusage MIT; onlardan biçim bilgisi alıyoruz, kod kopyası yok).
4. **Para birimi**: USD (fiyatlar USD). TRY sonraki sürüme.
5. **Hook yok** v0.1'de; dosya izleme üç aracı da kapsıyor.

## 9. Verilen kararlar
- GitHub reposu **public** (2026-12-03).

## 10. Sonraya kalanlar
- **Developer ID imzası + notarization** (macOS): DMG'yi ad-hoc yerine Developer ID ile imzala, `notarytool` ile notarize et, `stapler` ile damgala; README'deki "sağ tık → Aç" adımı kalkar. Kutluhan'ın kararıyla sonraya bırakıldı (2026-12-03).

## 11. v0.2 planı (2026-12-03)

Kutluhan'ın kararları:
- Panel **sade kalır** (bugünkü düzen). Ek bilgiler (sağlayıcı detayı, projeler, kotalar) varsayılan
  kapalı; Ayarlar → "Panel" sekmesinden tek tek açılır, açılınca panelde katlanır bölüm olarak görünür.
- Kotalar: isteğe bağlı, varsayılan kapalı anahtar. Açılınca kimlik salt okunur alınır, yalnız resmî
  uç noktalara gidilir, ayarda ne yaptığı yazar.
- Para birimi USD / EUR / TRY; kur frankfurter.dev (ECB), günde bir, önbellekli, kapatılabilir,
  elle kur girilebilir.
- Windows: Wails v3 (Go + HTML/CSS), Mac'ten çapraz derlenir.
- Linux: Ubuntu (.deb) + Arch (PKGBUILD), arm64 ve x86_64. Kutluhan'ın VM'leri arm64; x86_64 bir
  arkadaşta denenecek.
- Faz aralarında commit + push, sormadan.

| Faz | İş |
|---|---|
| 8 | Panel: Pulse çerçevesi, turuncu-siyah ton, açılış animasyonu (yukarıdan yaylı iniş, kartlar sırayla), sütunlar aşağıdan yukarı yükselir, rakamlar sayarak değişir. Tooltip panel açıkken kapalı, "Not found" satırı Ayarlar'a, `gemini-pro-orchestrator-g1-pro` eşlemesi. |
| 9 | Ayarlar: aynı tema, kayan sekme hapı, animasyonlu geçiş; para birimi (USD/EUR/TRY) + kur; bütçe uyarısı; "Panel" sekmesi (ek bölümleri aç/kapat). |
| 10 | Ek bölümler (yerel veri): sağlayıcı detayı (bugün / 30 gün, son token, en çok kullanılan model), en çok kullanılan projeler, 30 günlük dönem, kapsam satırı; ⌘R, panel kısayolu, PNG paylaş, CSV/JSON dışa aktar. |
| 11 | Kotalar (isteğe bağlı): Claude oturum/haftalık, Codex, Antigravity; sıfırlanma süresi, biter tahmini. |
| 12 | Linux eşitleme (GTK: tema, animasyon, para birimi, ek bölümler) + Arch PKGBUILD + `docs/linux/` belgeleri. |
| 13 | Windows: çekirdeğe Windows yolları, Wails v3 tepsi uygulaması, kurulum paketi + `docs/windows/` belgeleri. |
| 14 | README, ekran görüntüleri, `v0.2.0` sürümü. |

### v0.2 sonuçları

- **Faz 8 (bitti):** Kor turuncusu → siyah panel, Pulse kartları (simge + başlık + çip), panel menü çubuğundan yaylı iner, bölümler sırayla belirir, sütunlar tabandan sırayla yükselir (dönem değişince yeniden), toplam sayarak gelir, Reduce Motion'da yalnız solma. Tooltip panel açıkken kapalı. `gemini-pro-orchestrator-g1-pro` = Orchestrator (Argon) → `gemini-4-argon`; çekirdek açılışta deftere takma adları uygular, eski günler de yeniden fiyatlanır.
- **Faz 9 (bitti):** `core/internal/fx` (frankfurter.dev, günde bir, önbellek, `--no-fx`; yalnız USD dışı seçiliyken indirir), anlık görüntüde isteğe bağlı `fx`. Ayarlar baştan: aynı tema, kayan sekme hapı (Genel · Para · Sağlayıcılar · Karakter), kartlar ve sırayla beliriş. Para sekmesi: USD/EUR/TRY, elle kur, günlük/aylık bütçe (%80 ve %100'de bildirim, panelde "bütçenin %N" çipi), abonelik ücretleri seçili para biriminde. "Panel" sekmesi Faz 10'a kaldı (açılacak bölümler orada doğuyor).
- **Faz 10 (bitti):** Defter artık her kaydı proje klasörüne göre de tutar; eski defterler ilk açılışta diskteki kayıtlardan bir kez doldurulur (gerçek defterde 4,7 sn, toplamlara dokunmaz). Anlık görüntüde `by_project` (ilk 8), `last30` dönemi, `coverage.files/skipped`. Ayarlar > Panel: Araç ayrıntıları (satıra tıkla: girdi/çıktı/önbellek, oturum, en çok model, 30 gün), Projeler kartı, seçicide 30g, kayıt kapsamı satırı, ⌥⌘U kısayolu; hepsi varsayılan kapalı. Altbilgide "…" menüsü: Yenile (⌘R), Görsel olarak kopyala, CSV/JSON dışa aktar.
- **Faz 11 (bitti):** Abonelik limitleri (Ayarlar > Panel > Limitler, varsayılan kapalı): çekirdekte `internal/quota` ve `watch --quotas` (15 dk'da bir, 429'da saatte bir, okunamayan sağlayıcı son değerini korur) + `usageai-core quota`. Claude: Anahtar Zinciri/`.credentials.json` → `api.anthropic.com/api/oauth/usage` (oturum, hafta, Opus/Sonnet haftası; süresi dolmuş oturum gönderilmez). Codex: `auth.json` → `chatgpt.com/backend-api/wham/usage` (5 sa/hafta/ay penceresi, plan). Antigravity: `agy -p /usage --output-format json` (Gemini ve Claude/GPT kovaları); oturum dosyası yoksa çalışmaz, çünkü oturumsuz `agy` tarayıcıda Google girişi açıyor, bir kez hata verince bir daha denenmez. Panelde "Limitler" kartı: sağlayıcı, plan çipi, pencere başına yüzde, sıfırlanma zamanı, %90'da kırmızı. Gerçek makinede üçü de okundu (Claude 2, Codex 1, Antigravity 4 pencere).
- **Faz 12 (bitti):** Linux uygulaması Mac ile eşitlendi: ember teması (turuncu-siyah degrade, kartlar, hap dönem seçici, zorunlu koyu), açılışta sırayla beliren bölümler, alttan sırayla büyüyen grafik çubukları, dolarak gelen pay/limit çizgileri (yalnız açılışta ve dönem değişince; "animasyonları kapat" ayarına uyar). Model: `fx`, `by_project`, `coverage.files/skipped`, `last30`, `quota`. Tercihler beş sayfa (Genel · Panel · Para · Sağlayıcılar · Karakter): USD/EUR/TRY, elle kur, günlük/aylık bütçe (Gio bildirimi, `$XDG_STATE_HOME/usageai-bar/budget.json`), ek bölümler ve limitler varsayılan kapalı. Menüde Yenile (Ctrl+R), CSV/JSON dışa aktar. Paketler: `.deb` amd64 + arm64 (sunucuda üretildi, amd64 temiz Ubuntu'ya `apt` ile kuruldu), `linux/packaging/arch/PKGBUILD` x86_64 + aarch64 (Arch konteynerinde derlendi, Go testleri geçti, `pacman -U` ile kuruldu). Testler Ubuntu 24.04 ve 26.04'te 19/19. ARM (arm64 .deb, Arch Linux ARM) sunucuda emülasyon olmadığı için Gemini'nin VM testine kaldı. Gemini belgeleri: `docs/linux/` (Ubuntu 26.04 ARM VM, Arch ARM: archboot ISO önerilen yol, indirilen rootfs elle kurulum yedek yol, x86_64 archinstall; kurulum, 31 maddelik test listesi, sorun giderme, rapor şablonu).
- **Faz 13 (bitti):** Windows uygulaması `windows/` (Go + Wails v3.1.0, ayrı Go modülü, npm yok): tepsiye bağlı çerçevesiz panel (sol tık aç/kapa, odak kaybında kapanır, sağ tık menü), Mac panelinin aynısı düz HTML/CSS/JS ile: ember degrade, kayan dönem hapı, sayarak gelen tutar, alttan sırayla yaylanarak büyüyen yığılı çubuklar, dolan pay/limit çizgileri, açılırken tepsiden "hiçten" büyüme, sağdan kayan animasyonlu Ayarlar (Genel · Panel · Para · Sağlayıcılar). Go tarafı: `usageai-core watch` çocuk süreç (konsolsuz, `--exit-on-eof`, çökmede artan bekleme), ayarlar `%APPDATA%\UsageAI-Bar\settings.json`, bütçe bildirimi (Wails notifications), girişte başlat (HKCU Run), CSV/JSON dışa aktarma (kaydet penceresi), tur sesi (winmm), tek örnek, tepsi karakteri Go'da çizilir (bit/orbit/bars; çalışırken yürür, tur bitince zıplar; açık/koyu görev çubuğu için iki renk). Çekirdek: Windows veri yolu `%LOCALAPPDATA%\UsageAI-Bar`. `scripts/build-windows.sh <sürüm>` Mac'te amd64 + arm64 için çapraz derler: simge/manifest/sürüm bilgisi (syso), taşınabilir zip ve yönetici izni istemeyen NSIS kurucu. Testler: Go 8 test (ayar, bütçe, CSV, para/token, olay okuma, çekirdek süreci, simge, çeviri tamlığı), staticcheck temiz (darwin + windows), panel ve ayarlar ekransız Chromium'da sahte veriyle EN/TR render edildi. CI'a Windows işi eklendi. Gerçek Windows'ta deneme Gemini'ye kaldı: `docs/windows/` (Windows 11 ARM64 VMware Fusion, x64, kurulum, 35 maddelik test listesi, sorun giderme, rapor şablonu).
- **Faz 14 (bitti):** `v0.2.0`. Windows CI ilk koşuda gerçek bir hata yakaladı: Antigravity SQLite URI'si Windows yolunda (`C:\…`) bozuluyordu (SQLite `file://` sonrasını sunucu adı sanıyor); `fileURI` artık `file:///C:/…` üretir, testli. Çekirdek testleri Windows'ta da ev klasörünü yalıtıyor (`USERPROFILE`). README üç platforma göre yenilendi: Windows rozeti ve kurulumu, Arch kurulumu, ekler/limitler/para birimi/bütçe/dışa aktarma özellikleri, ağ kuralları, `quota` komutu ve `--no-fx`/`--quotas` bayrakları; ekran görüntüleri demo kayıtlardan ekransız Chromium'da (varsayılan panel, Ayarlar > Panel, tüm ekler açık), hero alt satırı "MAC · LINUX · WINDOWS TRAY". Sürümler 0.2.0 (`project.yml`, Linux `__version__`, metainfo, Dockerfile). Paketler: evrensel DMG, `.deb` amd64 + arm64 (sunucuda), Windows x64 + ARM64 kurucu ve zip, tek başına çekirdekler (darwin/linux/windows), `PKGBUILD` (etiket arşivinin gerçek sha256'sı). Kutluhan'ın kalan işleri: `docs/BENIM-YAPACAKLARIM.md` (VM testleri, limit denemesi, Developer ID, Windows imzası).
