# UsageAI Bar — Tanıtım Sitesi, v0.3.0 Paketleme ve Sunucu Yayını Planı

> Hedef adres: `https://usageai.kutluhangil.dev` (`macmini-server` üzerinde Docker + Cloudflare Tunnel `usageai-site`)
> Dil: Türkçe (`/`) ve İngilizce (`/en/`) · Tema: Tek tema (Perde taş kâğıt `#ebe9e5` + mürekkep `#151514`, koyu mod anahtarı yok)
> Etkileşim: `SplitGapHero` ilk ekran + Perde kalıbında `macOS / Windows / Linux` seçicili ve otomatik/tıklanabilir bölümlü canlı uygulama turu (`Take the tour` / `Uygulamayı dene`)

---

## 0. Ortam ve Araç Doğrulaması (Hazır)

Yapılan ön araştırmada üç platform derlemesi ve sunucu yayını için tüm araçların bu makinede ve `macmini-server`'da hazır olduğu doğrulandı:

- **macOS derleme (Mac):** `xcodegen`, `xcodebuild`, `swiftlint` kurulu → evrensel (`arm64 + x86_64`) `.app` ve `.dmg` üretilebilir.
- **Windows çapraz derleme (Mac):** `~/go/bin/wails3` ve `/opt/homebrew/bin/makensis` kurulu → `amd64` ve `arm64` için `.zip` ve NSIS `-setup.exe` üretilebilir.
- **Linux derleme (`macmini-server`):** `docker --context macmini` (`29.10.1`, Intel `amd64`) aktif → sunucu üzerinde `.deb` (`amd64` + `arm64`) ve testler çalıştırılabilir (Docker Desktop kullanılmaz).
- **Cloudflare & GitHub (Mac):** `~/.cloudflared/cert.pem` ve `gh` CLI hazır → `usageai-site` tüneli ve `v0.3.0` GitHub Release doğrudan oluşturulabilir.

---

## 1. Mimari ve Tasarım Kararları

### 1.1 Yığın ve Klasör Yapısı (`site/`)
Prompttaki `SplitGapHero` gereksinimleriyle sunucudaki statik `nginx` mimarisini birleştiren yapı:
- **Çatı:** Vite + React 19 + TypeScript + Tailwind CSS v4 + shadcn dizin standardı (`@/` alias, `components.json`, `lucide-react`).
- **Neden `/src/components/ui`:** shadcn ekosistemindeki taşınabilir bileşenler `@/components/ui/<ad>` yolunu bekler; `split-gap-hero.tsx` bu klasöre konduğunda tip ve import yolları standart kalır.
- **Çok dilli statik çıktı:** Vite çoklu giriş (`index.html` → Türkçe `/`, `en/index.html` → İngilizce `/en/`). Her iki sayfa kendi `<html lang>`, `<title>`, OpenGraph ve açıklama etiketleriyle statik üretilir; sayfa içinden dil geçişi de anında çalışır.
- **Öz-barındırılan (self-hosted) fontlar:** `@fontsource/inter`, `@fontsource/inter-tight`, `@fontsource-variable/geist` ve `@fontsource/instrument-serif` paketleriyle tüm fontlar kendi sunucumuzdan yüklenir (Google Fonts dış isteği kaldırılır, sıkı `Content-Security-Policy` ile tam uyum sağlanır).

```text
UsageAI-Bar/
├─ site/
│  ├─ components.json                 # shadcn yapılandırması (@/components/ui)
│  ├─ index.html                      # Türkçe kök giriş (/)
│  ├─ en/index.html                   # İngilizce giriş (/en/)
│  ├─ package.json
│  ├─ tsconfig.json
│  ├─ vite.config.ts
│  ├─ public/
│  │  ├─ favicon.png                  # Token Totem simgesi
│  │  ├─ apple-touch-icon.png
│  │  ├─ og-cover.png                 # 1200×630 sosyal paylaşım görseli
│  │  ├─ hero-panel-tr.webp           # SplitGapHero için şeffaf kesim dikey ürün görseli (TR)
│  │  ├─ hero-panel-en.webp           # SplitGapHero için şeffaf kesim dikey ürün görseli (EN)
│  │  └─ tour/                        # İframe içi canlı etkileşimli UsageAI Bar sahnesi
│  ├─ src/
│  │  ├─ components/
│  │  │  ├─ ui/
│  │  │  │  └─ split-gap-hero.tsx     # Entegre edilen SplitGapHero bileşeni
│  │  │  ├─ InteractiveTour.tsx       # Perde tarzı 1200×750 sahne + bölüm çubuğu + OS seçici
│  │  │  ├─ FeaturesSection.tsx       # 02 — Özellikler (Geist + Instrument Serif italik vurgu)
│  │  │  ├─ RulesSection.tsx          # 03 — Kuralla dürüst (gizlilik & sayım ilkeleri tablosu)
│  │  │  ├─ DownloadSection.tsx       # 04 — İndir (macOS · Windows · Linux, ziyaretçi OS vurgulu)
│  │  │  ├─ FaqSection.tsx            # 05 — SSS (akordeon)
│  │  │  └─ Footer.tsx                # Altbilgi + telif/kaynak notu
│  │  ├─ data/
│  │  │  ├─ i18n.ts                   # TR ve EN tüm metinler
│  │  │  └─ release.ts                # v0.3.0 sürüm, boyut ve GitHub Releases bağlantıları
│  │  ├─ lib/
│  │  │  └─ utils.ts                  # cn() ve yardımcı işlevler
│  │  ├─ styles/
│  │  │  └─ globals.css               # Tailwind + Perde taş kâğıt (#ebe9e5) jetonları + cam sınıfları
│  │  ├─ App.tsx
│  │  ├─ main-tr.tsx
│  │  └─ main-en.tsx
│  ├─ tests/
│  │  └─ site.spec.ts                 # Playwright uçtan uca doğrulama (TR/EN, tur, OS seçici, mobil)
│  └─ deploy/
│     ├─ Dockerfile                   # nginxinc/nginx-unprivileged:1.30.1-alpine
│     ├─ nginx.conf                   # 8080, /health, CSP, önbellek başlıkları
│     ├─ compose.yaml                 # site + cloudflared (port açmaz, salt okunur)
│     └─ tunnel.env                   # Git dışı tünel anahtarı (.gitignore'da)
└─ scripts/
   └─ site-deploy.sh                  # Derle + test + macmini-server deploy + /health kontrolü
```

### 1.2 Görsel Dil ve Tek Tema Uyumu
- **Tek tema:** Koyu/açık anahtarı yok. `SplitGapHero`'nun alt ufuk alanı (`field: "#ebe9e5"`) doğrudan Perde'nin taş kâğıt zeminine (`#ebe9e5`, kartlar `#f5f4f1`, mürekkep `#151514`) bağlanır.
- **Gökyüzü ve ürün kesimi (`SplitGapHero`):**
  - Gökyüzü: açık atmosferik mavi-taş geçişi (`["#3f8ec4", "#84c0e2", "#e2ecef"]`) → ufukta `#ebe9e5` taş zemine kavuşur.
  - Ortadaki ürün (`product`): stok görsel yerine **UsageAI Bar'ın gerçek dikey ember paneli + üstte yürüyen Bit menü çubuğu hapı + Token Totem rozeti** (şeffaf zeminli `.webp`, ~`558×880` oranında). İmleçle 3B eğilir, birkaç saniyede bir üzerinden ışık parlaması (`sgh-glint`) geçer.
  - Başlık ikiye ayrılır:
    - TR: `left="Tokenlarını gör."` · `right="Maliyeti bil."`
    - EN: `left="Every token."` · `right="Priced live."`
  - Üst menüde `UsageAI Bar` (Token Totem ikonuyla), bölüm bağlantıları (`Tur`, `Özellikler`, `Kurallar`, `İndir`, `SSS`), `GitHub` ve `TR / EN` dil geçişi yer alır. Ana CTA ziyaretçinin işletim sistemini algılayıp doğrudan uygun indiriciye/bölüme götürür.
  - Türkçe büyük harf kuralı: `Windows`, `Linux`, `macOS`, `Claude Code`, `Codex`, `Antigravity`, `Gemini CLI` adları `<span lang="en">` ile korunur (`WİNDOWS` hatası önlenir).

### 1.3 `01 — Tur` Canlı Uygulama Önizlemesi (`perde.kutluhangil.dev` Kalıbı)
Görseldeki `Take the tour.` bölümüyle birebir aynı sahne ve kontrol mimarisi:
- **Üst başlık:** Solda `— 01 — TUR` + `Uygulamayı *dene.*` (`Take the *tour.*`), sağda açıklama (*"Bu sahne gerçek uygulamanın birebir kopyasıdır. Bölümler kendiliğinden ilerler; içeride istediğin yere tıklayabilirsin."*).
- **1200×750 Karanlık Sahne (`frame`):**
  - Seçili işletim sistemine göre masaüstü çerçevesi canlı değişir:
    - **macOS:** Üstte macOS menü çubuğu (sağda yürüyen piksel **Bit** + `~$6.79`), altından sarkan buzlu cam ember **UsageAI Bar** paneli.
    - **Windows:** Altta Windows 11 görev çubuğu ve sistem tepsisi (saatin yanında **Bit**), tepsinin üstünde açılan çerçevesiz Wails ember paneli.
    - **Linux:** Üstte Ubuntu GNOME barı (`Etkinlikler`, saat, sağda AppIndicator **Bit** + `$6.79`), ortada `Adw.HeaderBar`'lı GTK 4 **UsageAI Bar** penceresi.
  - Sahne içindeki uygulama `windows/frontend` kod tabanından uyarlanan gerçek etkileşimli arayüzdür:
    - Dönem geçişleri (`Bugün · Hafta · Ay · 30g · Yıl · Tümü`), sayarak değişen tutar ve alttan yaylanarak büyüyen yığılı grafik çubukları (üzerine gelince gün/tutar/token okunur).
    - Araç satırlarına tıklayınca açılan ayrıntılar, Projeler kartı, Abonelik Limitleri kartı.
    - Ayarlar ekranı (`Genel · Panel · Para · Sağlayıcılar · Karakter`), `USD / EUR / TRY` dönüşümü, karakter seçici (`Bit / Orbit / Çubuklar`) ve yeni eklenen **Güncellemeleri denetle** düğmesi!
- **Alt Cam Kontroller (Perde ile aynı düzen):**
  - Sol cam kapsül (`chapterbar`): `<` · `⏸/▷` · **Bölüm adı `1 / 6`**, alt açıklama satırı ve süre ilerleme çizgisi · `>`. İçeriye tıklandığında otomatik ilerleme duraklar.
    1. *Genel Bakış (`1/6`)* — Haftalık API karşılığı tutar, yığılı grafik ve 4 araç payı.
    2. *Canlı Oturum & Bit (`2/6`)* — AI çalışırken menü çubuğunda yürüyen Bit, "Şu an" satırı ve tur bitiş zıplaması.
    3. *Araç Ayrıntıları & Projeler (`3/6`)* — Girdi/çıktı/önbellek kırılımı ve dönemin en pahalı proje klasörleri.
    4. *Abonelik Limitleri (`4/6`)* — Claude, Codex ve Antigravity 5 saatlik ve haftalık kota pencereleri.
    5. *Para Birimi & Bütçe (`5/6`)* — Günlük ECB kurlarıyla `TRY`/`EUR` görünümü, bütçe çipi ve abonelik çarpanı.
    6. *Ayarlar & Güncelleme (`6/6`)* — Kayan sekmeli Ayarlar ve tek tıkla GitHub sürüm denetimi.
  - Sağ cam kapsül (`os` radiogroup): **`macOS` · `Windows` · `Linux`** (ziyaretçinin sistemini otomatik seçer, tıklayınca anında çerçeveyi değiştirir).

---

## 2. Faz Faz Uygulama Planı

### Faz 1 — Site İskeleti ve `SplitGapHero` Entegrasyonu (`site/`)
1. `site/` altında Vite + React 19 + TypeScript + Tailwind CSS v4 + `components.json` (`@/components/ui`) + `lucide-react` + `@fontsource/*` kurulumu.
2. `src/components/ui/split-gap-hero.tsx` bileşeninin eklenmesi:
   - Orijinal API, 3B tilt (`--sgh-px`/`--sgh-py`), bulut akışı ve parlama (`sgh-glint`) korunur.
   - Harici Google Fonts linki yerine yerel `@fontsource` fontları bağlanır; üst bara dil seçici (`TR / EN`) ve ikon desteği eklenir.
3. Gerçek uygulamadan şeffaf zeminli dikey ürün görsellerinin (`hero-panel-tr.webp`, `hero-panel-en.webp`) ve yeni **Token Totem** favicon / OG görsellerinin üretilmesi.

### Faz 2 — Canlı Uygulama Turu (`01 — Tur`) ve Sayfa Bölümleri
1. `public/tour/` altında gerçek UsageAI Bar panel/ayarlar kodunu kullanan, `postMessage` köprüsüyle dış bölüm çubuğu ve `macOS | Windows | Linux` çerçeve seçicisiyle haberleşen canlı önizleme sahnesinin kurulması.
2. Perde kalıbındaki cam bölüm çubuğu (`<`, `⏸/▷`, `1 / 6`, ilerleme çizgisi, `>`) ve işletim sistemi seçici kapsülün (`InteractiveTour.tsx`) yazılması.
3. Kalan bölümlerin TR ve EN içeriklerle tamamlanması:
   - `02 — Özellikler` (`FeaturesSection.tsx`)
   - `03 — Kuralla Dürüst` (`RulesSection.tsx` — gizlilik, salt okunur loglar, bilinmeyen fiyat `+` kuralı)
   - `04 — İndir` (`DownloadSection.tsx` — `v0.3.0` macOS DMG, Windows x64/ARM64 setup + zip, Ubuntu `.deb` amd64/arm64, Arch `PKGBUILD`)
   - `05 — SSS` (`FaqSection.tsx`) ve `Footer.tsx`.
4. Playwright ile masaüstü + mobil kırılım, TR/EN geçişi, tıklanabilirlik (`elementFromPoint`), konsol hatası = 0 ve canlı tur etkileşimi testlerinin yazılıp geçirilmesi.

### Faz 3 — `v0.3.0` Sürüm Artışı, `README.md` Revizyonu ve Üç Platform Derlemesi
1. Sürüm numarasının tüm hedeflerde `0.3.0` yapılması (`app/project.yml`, `linux/usageai_bar/__init__.py`, `metainfo.xml`, `linux/packaging/Dockerfile`, `PKGBUILD`, `site/src/data/release.ts`).
2. Uygulamanın yeni görsellerinin (Token Totem ikonu + Güncellemeler kartı açık Ayarlar + Panel) ekransız (offscreen) 2× çözünürlükte yeniden üretilip `docs/media/` altına konması.
3. `README.md` dosyasının `readme-tema` standardına sadık kalarak güncellenmesi:
   - Canlı site bağlantısı (`https://usageai.kutluhangil.dev`), `0.3.0` indirme komutları, "Check for updates" özelliği ve güncel ekran görüntüleri.
4. Üç platform paketlerinin üretilmesi ve `SHA256SUMS` hazırlanması:
   - **Mac'te:** `./scripts/release-macos.sh --install` → `dist/UsageAI-Bar-0.3.0.dmg`
   - **Mac'te:** `./scripts/build-windows.sh 0.3.0` → `dist/windows/UsageAI-Bar-0.3.0-windows-{amd64,arm64}-{setup.exe,zip}`
   - **`macmini-server` Docker'da (Mac'ten `--context macmini` ile):** `dist/linux/usageai-bar_0.3.0_{amd64,arm64}.deb`
   - **Mac'te:** 6 adet tekil `usageai-core-*` ikilisi + `PKGBUILD` + `SHA256SUMS`.
5. *(Kutluhan'ın git/release onayıyla)* `main` commit/push (AI imzasız, `git log -1` denetimli), `v0.3.0` etiketi, 15 dosyalı GitHub Release yüklemesi (`gh release create v0.3.0`) ve GitHub `About` homepage güncellemesi.

### Faz 4 — `macmini-server` Üzerine Yayın (`sunucu-yayin`)
1. `site/deploy/` dosyalarının hazırlanması (`Dockerfile`, `nginx.conf`, `compose.yaml`) ve `.gitignore`'a `site/deploy/tunnel.env`, `site/node_modules`, `site/dist` eklenip `git check-ignore` ile doğrulanması.
2. **Mac'te** Cloudflare Tunnel kurulumu (token ekrana yazdırılmaz):
   ```bash
   cloudflared tunnel create usageai-site
   cloudflared tunnel route dns usageai-site usageai.kutluhangil.dev
   (umask 077; printf 'TUNNEL_TOKEN=%s\n' "$(cloudflared tunnel token usageai-site)" > site/deploy/tunnel.env)
   ```
3. **Mac'ten `macmini-server`'a** yayın (`scripts/site-deploy.sh`):
   ```bash
   docker --context macmini compose -f site/deploy/compose.yaml up -d --build
   ```
4. Doğrulama ve kayıt:
   - `usageai-site-cloudflared-1` günlüğünde 4 `Registered tunnel connection` satırı.
   - `https://usageai.kutluhangil.dev/health`, `/` ve `/en/` üzerinde HTTP 200 kontrolü.
   - `~/.config/agents/macmini-server.md` ve `~/Neural-Vault/Projects/UsageAI-Bar/UsageAI-Bar.md` güncellemesi.
