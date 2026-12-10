# Burnrate 0.6.0 — QuotaDeck birleşmesi, DotTiles tasarımı, kurulum ekranı

Tarih: 2026-12-09 · Durum: **uygulamada** (bkz. "İlerleme").
Her faz tek başına biter, test edilir, raporlanır; faz sonunda commit + push.

---

## 1. QuotaDeck'te ne var (kod incelemesi, 2026-12-09)

QuotaDeck bir Rust / Tauri 2 uygulaması, arayüzü React. Cargo workspace olarak beş parçaya ayrılıyor:
`core`, `providers`, `sysmon`, `app` ve `cli`. Rust kodu yaklaşık 90 bin satır (çoğu test ve fixture),
React kodu yaklaşık 12 bin satır. Lisansı GPL-3.0; Burnrate MIT.

### 1.1 Yapay zekâ kotaları (QuotaDeck'in asıl işi)

| Özellik | Nasıl çalışıyor | Burnrate'te durum |
|---|---|---|
| Claude 5 sa + 7 gün penceresi, **ölçülmüş** | Claude Code'un statusline komutuna küçük bir shim takılıyor. Claude Code bu komuta zaten `rate_limits` gönderiyor; shim yalnız onu okuyor. `settings.json` yalnız onayla değişiyor, önceki komut zincirleniyor, tek tıkla geri alınıyor. | Yok. Burnrate kotayı ağdan çekiyor: Keychain'deki token ile `api.anthropic.com/api/oauth/usage`, isteğe bağlı. |
| Codex pencereleri, **ölçülmüş** | Codex kendi oturum kayıtlarına `token_count` içinde `rate_limits` yazıyor (`~/.codex/sessions`). Pencere `window_minutes` alanına göre sınıflanıyor, anahtar adına güvenilmiyor. | Yok. Burnrate ağdan çekiyor: `auth.json` ile chatgpt.com, isteğe bağlı. |
| Antigravity "model doldu, X'te açılır" | `cli-*.log` dosyalarının sonu tersten okunuyor: `QUOTA_EXHAUSTED` + `quotaResetTimeStamp`. Ayrıca `history.jsonl`'den istem sayısı. Canlı kota için `agy -p /usage` isteğe bağlı. | Kısmen var: `agy /usage` isteğe bağlı. Kayıtlardan okunan "doldu" bilgisi yok. |
| Copilot CLI | `session-state/*/events.jsonl`: oturum sonunda yazılan tüketim, `quota_exceeded` hatası, plan hakkından kesin tavan. | Yok |
| OpenCode · pi · Amp · Droid | Token ve maliyet; QuotaDeck'te varsayılan olarak gizli. | Yok (Gemini CLI var) |
| Plan tahmini (`plan.rs`) | Abonelik planından API-eşdeğeri maliyet tavanı çıkarıyor; o sağlayıcının herhangi bir penceresi gerçek yüzde bildirirse tavanı ona göre düzeltiyor. Sonuç **derived** (türetilmiş) rozetiyle gösteriliyor. | Yok |
| Hız tahmini (`pace.rs`) | Pencere sıfırlanmadan dolacak mı? Sonuç: *sağlıklı*, *riskte* veya *aşacak*. | Benzeri var, ama yalnız ay sonu maliyet tahmini |
| Anormal saat (`burst.rs`) | Kullanıcının alışkanlığına uymayan bir saatlik harcamayı yakalıyor (örneğin gözetimsiz çalışan bir ajan). | Yok |
| Horizon şeridi, 30 günlük ısı haritası, model/proje/ajan kırılımı, son oturumlar | — | Kısmen var: Projeler kartı ve Oturumlar kartı |
| Güven rozetleri | Her pencerede **measured** / **derived** / **stale** / **idle** rozeti. Bilinmeyen fiyat "—" olarak gösteriliyor. Sağlayıcı durumu açık: kurulu değil, kayıt yok, izin yok, okuma hatası. | Kısmen var: fiyatsız token gösterimi ve kaynak hataları |
| Kota uyarıları | Eşik altına inince bildirim | Bütçe uyarısı var, kota uyarısı yok |
| JSON / CSV dışa aktarma | — | Var |
| CLI (`quotadeck`) | — | Var: `burnrate-core json/summary` |
| macOS widget (WidgetKit) | App Group üzerinden toplu veri | Yok (Developer ID bekliyor) |

### 1.2 Mac izleme (yalnız macOS, yalnız doğrudan DMG sürümü)

- **CPU:** toplam yük, çekirdek başına ve küme başına (Efficiency / Performance / Super), yük ortalaması, açık kalma süresi.
- **Bellek:** Activity Monitor gibi sayılıyor (wired, sıkıştırılmış, swap). Basınç: Normal / Warning / Critical.
- **Disk:** birimler, okuma/yazma hızı, SMART durumu.
- **Ağ:** iniş/çıkış hızı. Loopback ve VPN sayılmıyor, ping atılmıyor.
- **Süreçler:** en çok kaynak kullanan 50 süreç; ad, bellek, %CPU, enerji (W).
- **GPU:** kullanım yüzdesi.
- **Sıcaklıklar:** AppleSMC, yedek olarak HID olay sistemi; IOReport ile güç. Okunamayan sensör "yok" diye gösteriliyor, tahmin edilmiyor.
- **Fanlar:** devir okuma. QuotaDeck'te ayrıca kontrol var (Auto / Cool / Max, root yardımcısı); **Burnrate'e alınmıyor** (karar 4).
- **Sağlık skoru (0–100):** CPU 30, bellek 25, disk 20, termal 15, IO 10 ağırlıklı. SMART hatası varsa skor en fazla 44.
- **Termal durum** ve son 5 dakikanın tepe değeri; "SoC Heat Field" ısı haritası.
- **Keep Awake:** tek anahtar, uygulama kapanınca bırakılıyor.
- **Uyarılar:** CPU 90 °C üstü, boş disk 20 GB altı, bellek kritik, sağlıksız konteyner. Aynı uyarı en fazla 30 dakikada bir.
- **Geçmiş:** dakikalık özetler, 7 gün saklanıyor.
- **Örnekleme hızı:** dashboard açıkken 1 sn, yalnız popover açıkken 2 sn, ikisi de kapalıyken 10 sn (yalnız menü çubuğu metni). Ölçülen maliyet tur başına yaklaşık 1 ms CPU, 9 MB RSS.

### 1.3 Docker

`docker` CLI yalnız okuma komutlarıyla çalıştırılıyor: `info`, `ps`, `stats --no-stream`, `system df`.
Konteynerler Compose projesine göre gruplanıyor; sağlık durumu, CPU ve bellek gösteriliyor.
Docker kapalıysa ya da kurulu değilse ayrı bir boş ekran çıkıyor.

### 1.4 Arayüz

- **Menü çubuğu:** `48° · 76%` öneki ve en dar kotanın yüzdesi. Kota azaldığında turuncu ya da kırmızı nokta.
- **Popover** (360×640):
  - başlık ve sağlık hapı;
  - AI kotası 2×2;
  - CPU, Bellek, Disk ve Docker modülleri;
  - Fan, Güç, Ağ ve Awake yuvarlakları;
  - termal şerit;
  - "Open Dashboard" düğmesi.
- **Dashboard** (1180×760): Overview · Mac · Docker · AI sekmeleri; zaman aralığı (1 sa · 24 sa · 7 g) ve arama.
- **Diller:** İngilizce, Türkçe, Almanca, İspanyolca.

---

## 2. Birleşme stratejisi

**Temel karar:** Kod taşınmayacak, **mantık yeniden yazılacak**. Burnrate'in mimarisi kalıyor:
Go çekirdeği, macOS'ta Swift, Windows'ta Wails, Linux'ta GTK. Rust/Tauri katmanı alınmıyor.
Aynı makinede iki dil ve iki çekirdek, ikinci bir okuma döngüsü ve iki kat bellek demek.

| QuotaDeck parçası | Burnrate'te nereye | Neden |
|---|---|---|
| `providers/*` (log ayrıştırıcıları) | `core/internal/sources/*` (Go) | Burnrate zaten aynı kayıtları okuyor. Eksik olanlar eklenecek: Codex `rate_limits`, Antigravity `QUOTA_EXHAUSTED`, Copilot. |
| `core/pace, plan, burst, breakdown, sessions` | `core/internal/limits/*` (yeni, Go) | Saf hesap; platformdan bağımsız, testleri birebir taşınabilir. |
| Claude statusline shim | Go çekirdeğinde `burnrate-core statusline` alt komutu + kurulum/geri alma | Burnrate'in kendi binary'si shim olur; ayrı bir script gerekmez. |
| `sysmon/*` (IOKit, SMC, HID, IOReport) | Swift, `app/Packages/MacMonitor` (yeni paket) | Go çekirdeği `CGO_ENABLED=0` ile çapraz derleniyor; IOKit için cgo gerekir, bu da derlemeyi bozar. Swift'te IOKit doğal olarak kullanılabiliyor. |
| `sysmon/docker.rs` | `core/internal/docker` (Go) | `docker` CLI her platformda aynı; Windows ve Linux da kazanır. |
| `app/fanhelper/main.swift` | **Alınmıyor** | Fan kontrolü çıkarıldı (karar 4). Yalnız fan devri okunur. |
| React arayüzü | Atılıyor; SwiftUI (macOS), HTML (Windows), GTK (Linux) yeniden çiziliyor | Tasarım zaten baştan değişiyor. |
| Fixture'lar (`providers/tests/fixtures`) | `core/testdata/` altına | Gerçek kayıt şekilleri; değerli. |

**Lisans:** QuotaDeck GPL-3.0, Burnrate MIT. İkisinin de tek yazarı sensin; kendi kodunu MIT ile
yeniden lisanslayabilirsin. Taşınan dosyalar MIT olur. SMC okuma kodunda macmon'dan (MIT) alınan
parça var; atfı `licenses/` altına taşınır.

---

## 3. Tasarım dili: DotTiles

Referans: Louis Studios'un **DotTiles** bileşeni.
- **Karolar:** siyah cam metrik karoları.
- **Rakamlar:** nokta matrisi (dot-matrix); sayı açılışta nokta nokta sayarak gelir.
- **Alt görseller:** kendini çizen görseller (slider, steps, dots, blocks, rise).
- **Zemin:** kum rengi (`#efe4d4`) üstünde bulanık renk lekeleri: teal `#1E8A9C`, pembe `#E82494`, sarı-yeşil `#C8C434`, turuncu `#EE8440`.

### 3.1 Burnrate'e uyarlama

- **Panel zemini:** kum rengi ve bulanık renk lekeleri, **opak**. Masaüstü arkadan görünmez.
  - Geçen sefer buzlu cam şikâyeti vardı; burada camın arkasında masaüstü değil, kendi renk lekelerimiz duruyor.
- **Karolar:** siyah cam.
  - %84 opak siyah; kenarlardan arkadaki renkler hafifçe sızar.
  - Altta yumuşak gölge, 0,5 px iç çizgi.
  - Köşeler yaklaşık %14,6.
- **Mürekkep:** beyaz. İkincil metin beyazın %54'ü, birim %82'si.
- **Büyük sayılar:** nokta matrisi.
  - 7 satır, rakamlar 5 sütun.
  - Fonta eklenecek glifler: `$ , . : % - h m k M B ~`.
  - Sayı açılışta sayarak gelir; canlı değer hafifçe oynar (jitter); "Hareketi Azalt" açıksa statik.
- **Başlık ve gövde yazısı:** SF Pro Text, ince (400). Büyük başlıklar sıkı harf aralıklı (−0,028 em).
- **Alt görseller ve Burnrate verisi:**

  | DotTiles görseli | Burnrate'teki kullanımı |
  |---|---|
  | slider | Bütçe yüzdesi; kota penceresi (işaret = doluluk, parlayan çizgiler = geçen süre) |
  | steps | Günlük harcama grafiği |
  | dots | Saatlik aktivite (bugün) |
  | blocks | Oturumların zaman çizelgesi |
  | rise | Ay ilerleyişi / tahmin |

- **Araç renkleri:** Siyah-beyaz dilde araçları ayırmak için sağlayıcı rengi yalnız küçük bir noktada ve
  karonun lekesinde kalır (Claude turuncu, Codex mor, Antigravity nane).
- **Menü çubuğu:** Maskot karakterler kalır. İsteğe bağlı olarak `48° · 76%` öneki ve en dar kotanın
  yüzdesi gösterilir.

### 3.2 Panel düzeni (ekran görüntüsü 6'daki mantık korunarak)

1. **Üst:** Burnrate yazısı + tarih · durum hapı (Boşta / Çalışıyor) · Bugün/Hafta/Ay/Yıl/Tümü.
2. **Kahraman karo** (geniş): maliyet, nokta matrisi. Altında bütçe slider'ı ve ay sonu tahmini.
3. **Limitler** (yeni, 2×2): Claude 5 sa · Claude 7 gün · Codex · Antigravity.
   - Karonun içeriği: yüzde, slider, "3 sa 12 dk'da sıfırlanır" ve measured/derived rozeti.
4. **Token · Süre** (2 karo): dots ve blocks görselleri.
5. **Harcama** (geniş): steps görseli.
6. **Araçlar:** satırlar, sağlayıcı noktası, maliyet, token, süre.
7. **Oturumlar:** proje · dal · istemci · süre.
8. **Mac** (yeni, katlanabilir, yalnız macOS): CPU · Bellek · Sıcaklık · Disk karoları ve sağlık skoru. Docker özeti.
9. **Alt:** son yenileme · Dashboard · Ayarlar · Çık.

Panel 340 px genişlikte kalır. Yükseklik artınca bölümler katlanabilir; açık/kapalı durumu hatırlanır.

---

## 4. Kurulum ekranı

**4a. DMG penceresi.** Mevcut arka plan UsageAI dönemine ait: pastel damlalar ve ok. Yerine DotTiles diliyle yenisi gelir:
- kum zemin ve bulanık renk lekeleri;
- ortada iki siyah cam karo: solda uygulama ikonu, sağda Applications klasörü;
- aralarında nokta matrisinden bir ok, noktalar soldan sağa yanar;
- altta "Sürükle → Applications" yazısı, ince.

Görsel elle çizilmez; koddan üretilir. Bir SwiftUI sahnesi PNG'ye çizilir (1× ve 2×), `PanelSnapshotTests`'teki
yolla. Böylece tasarım değişince yeniden üretmek tek komut olur. Windows kurucu görselleri ve Linux görseli de aynı sahneden çıkar.

**4b. İlk açılış karşılama penceresi** (önerim, onay bekliyor). Uygulama ilk kez açıldığında 4 adımlı küçük bir pencere:
1. **Hoş geldin:** nokta matrisinde "Burnrate", karolar açılış animasyonuyla gelir.
2. **Bulunan araçlar:** Claude, Codex, Antigravity, Gemini ve Copilot için kurulu/kurulu değil durumu, kayıt sayısı.
3. **Limitler:**
   - Claude için statusline onayı; ne değişeceği açıkça gösterilir, geri alma düğmesi var.
   - Codex kayıtlardan otomatik.
   - Antigravity canlı kota anahtarı.
4. **Tercihler:** bütçe, para birimi, girişte başlat, menü çubuğu içeriği. Bitir.

---

## 5. Fazlar

| Faz | İş | Çıktı / bitti sayılır |
|---|---|---|
| **0** | Kararlar, lisans notu, QuotaDeck fixture'larını taşıma, `CLAUDE.md` kurallarına yeni istisnalar: Docker CLI, statusline yazımı, özel IOKit API'leri | Kurallar yazılı, fixture'lar `core/testdata`'da |
| **1** | **DotTiles tasarım sistemi (macOS):** `DotMatrix` (Canvas, nokta fontu, sayarak gelme, jitter), `DotTile` (cam karo, gölge, hover kalkışı), 5 alt görsel, kum + leke zemini, tokenlar | Bileşen galerisi snapshot testleri; Hareketi Azalt saygısı |
| **2** | **Panelin yeniden çizimi** mevcut veriyle; Ayarlar penceresi de aynı dile geçer | Panel/Ayarlar snapshot'ları, gerçek uygulamada göz kontrolü |
| **3** | **Kurulum ekranı:** DMG arka planı (koddan, 1×/2×), Windows/Linux kurucu görselleri; ilk açılış karşılama penceresi | Yeni DMG, karşılama penceresi |
| **4** | **Çekirdek, ölçülmüş limitler (Go):** Codex `rate_limits`, Antigravity `QUOTA_EXHAUSTED`, Claude statusline shim (kur/geri al), Copilot; `limits` şeması (Go, Swift, Python, API.md, fixture) | Testler, gerçek kayıtlarda doğrulama |
| **5** | **Hesaplar (Go):** pencere, hız (sağlıklı/riskte/aşacak), plan tavanı (derived), anormal saat, kırılım, son oturumlar | QuotaDeck testlerinin Go karşılıkları geçiyor |
| **6** | **Limitler arayüzü:** 2×2 kota karoları, rozetler, sıfırlanma sayacı, kota uyarıları, menü çubuğunda en dar kota | Snapshot + gerçek veri |
| **7** | **Mac izleme (Swift paketi):** CPU/bellek/disk/ağ/süreç/GPU/SMC sıcaklık/fan devri/güç/sağlık skoru; örnekleme hızları; panelde Mac bölümü, menü çubuğunda `48°` | Activity Monitor ile tutarlı değerler, tur başına CPU ölçümü |
| **8** | **Docker (Go, her platform):** salt okunur CLI, Compose grupları, kapalı/kurulu değil boş ekranı | Testler, kapalıyken doğru durum |
| **9** | **Dashboard penceresi** (macOS): Overview · AI · Mac · Docker; ısı haritası, kırılımlar, oturumlar, dışa aktarma; 7 günlük sistem geçmişi; uyarılar; Keep Awake | Snapshot + gerçek kullanım |
| **10** | **Windows ve Linux:** yeni tasarım + limitler + Docker (Mac izleme yok) | Windows `-race`, GTK testleri, VM kontrolü |
| **11** | **Site, README, tanıtım turu:** yeni tasarım, yeni özellikler, ekran görüntüleri | Deploy, E2E |
| **12** | **Sonra (Developer ID gelince):** WidgetKit, notarize | — |
| **13** | **Yayın 0.6.0** ve QuotaDeck reposunun kapanışı | GitHub sürümü, QuotaDeck'e son not |

Tahmini büyüklük: 1–3 ve 6 en çok tasarım işi; 4–5 en çok çekirdek işi; 7 en riskli olanı (özel
API'ler). Her faz sonunda ekran görüntüsü ve rapor.

---

## 6. Kararlar (Kutluhan, 2026-12-09)

1. **Kota okuma:** QuotaDeck'in ağsız yöntemi varsayılan. Codex kayıtlardan, Claude statusline shim'iyle
   (onaylı, geri alınabilir), Antigravity kayıtlardan. Bugünkü ağ yöntemi "canlı kota" adıyla isteğe bağlı
   ve kapalı kalır; mevcut kullanıcı için davranış bozulmaz.
2. **Zemin:** DotTiles'taki gibi kum rengi (`#efe4d4`) ve renk lekeleri. Tek tema; koyu tema yok.
   Eski kart renk stilleri (sunset, ocean, …) kalkar.
3. **Karolar:** DotTiles'taki gibi yarı saydam siyah cam (%84), arkada panelin renk lekeleri.
4. **Fan kontrolü:** çıkarıldı. Yalnız fan devri okunur; root yardımcısı yok.
5. **Ek sağlayıcı:** yalnız Copilot CLI.
6. **Dashboard:** menü çubuğu paneli özet, büyük pencere ayrıntı.
7. **Diller:** İngilizce ve Türkçe; varsayılan İngilizce.
8. **QuotaDeck reposu:** birleşme bitince Kutluhan siler; arşiv yok. Taşınmaya değer her şey
   (fixture'lar, lisans atfı, belgeler) silmeden önce Burnrate'e alınmış olmalı.
9. **Maskot:** menü çubuğu karakterleri bugünkü renkleriyle kalır.
10. **Sürüm:** yanıt verilmedi; varsayılan **0.6.0**.
11. **Mockup (2026-12-09):** panel düzeni **B** (ekran 6 sırası + DotTiles; listeler okunur yazı, nokta matrisi
    yalnız büyük sayılarda). DMG penceresi ve ilk açılış karşılaması mockup'taki gibi onaylandı.
12. **Çalışma şekli:** faz faz; her faz sonunda commit + push (Kutluhan'ın onayı, 2026-12-09).

## 7. İlerleme

| Faz | Durum |
|---|---|
| 0 | Bitti: fixture'lar `core/testdata/quotadeck/`, QuotaDeck notları `docs/quotadeck/`, `CLAUDE.md` kuralları |
| 1 | Bitti: `DotTiles.swift` (tokenlar, kum + leke zemini, cam karo, etiket, rozet), `DotMatrix.swift` (7 satırlık nokta fontu, sayarak gelen sayı), `DotVisuals.swift` (slider, steps, dots, blocks, rise; kendini çizer). Lekeler blur yerine radyal gradyan (snapshot'ta da aynı, daha ucuz). Sürekli jitter yok: panel açıkken boş CPU'yu korumak için yalnız sayma animasyonu. Galeri: `DotTilesTests.rendersGallery` |
| 2 | Bitti (macOS): panel B düzeninde — başlık + durum hapı, kum seçici, maliyet karosu (nokta sayı, bütçe slider'ı, ay sonu tahmini), Limitler 2×2, Token/Aktif süre (h:mm), Harcama (step bars, üzerine gelince gün), Araçlar (oturum sayısı rozette), Oturumlar, alt satır. Ayarlar kum zemin + cam kartlar. Vice City teması, kart stilleri, kod yazan hap ve ışık süpürmesi kaldırıldı. Paylaşım görseli de yeni dilde |
| 3 | Bitti: kurulum görselleri artık tamamen koddan (`scripts/make-installer-art.py`: kum + çiçeklenme, cam karolar, nokta ok; DMG 1×/2×, Windows wizard/header, Linux banner). Finder etiketi karonun altında kalsın diye karolar 120 pt; `.app` uzantısı gizli. İlk açılışta 4 adımlı karşılama penceresi (Hoş geldin, Bulunan araçlar, Limitler, Tercihler); `--show-welcome` ile tekrar açılır. Claude status line izni ve Copilot satırı Faz 4'te eklenecek. Eski yapay zekâ görselleri (`docs/design/raw/`), eski planlar (v0.4.0, v0.5.0) ve `dist/` altındaki eski çıktılar silindi |
| 4 | Bitti (çekirdek + macOS karşılama): snapshot'ta `limits` (Go, Swift, Python, API.md, fixture). Ağsız okuyucular `core/internal/limits`: Codex son 31 günün rollout'larındaki en yeni `rate_limits` (pencere uzunluğa göre: session/weekly/monthly), Antigravity son 8 günün `cli-*.log`'larındaki `QUOTA_EXHAUSTED` (model başına, sıfırlanınca düşer), Copilot bu ayın `quota_exceeded` hatası (ayın 1'i UTC'de düşer), Claude status line hook'unun durumu. Sıfırlanma geçince `stale`. `burnrate-core statusline` hook'u: yalnız `rate_limits` saklar, önceki komutu aynı girdiyle zincirler; `install` yedek alıp yalnız `statusLine`'ı değiştirir, `uninstall` dosya değişmediyse bayt bayt geri yükler (gerçek ayar dosyasının kopyasında doğrulandı). Copilot yeni sağlayıcı (`session.shutdown` model başına, API fiyatıyla; altın rengi). Karşılama Limitler adımında Claude İzin ver / İzin verildi · Geri al, kayıtlardan okunan araçlar satırı ve canlı kota; Ayarlar'da da aynı satır. Bu makinede Codex kayıtlarında `rate_limits` yok, son 8 günde Antigravity tükenmesi yok: liste boş, doğru. Windows/Linux'ta hook düğmesi Faz 10'da |
| 5 | Bitti (çekirdek): ledger son 35 günü 15 dakikalık dilimlerde ve oturum özetlerinde tutar (eski ledger bir kez loglardan doldurulur; ilk açılış ~3 sn, sonra 0,14 sn). `core/internal/forecast`: her ölçülen pencereye `pace` (kısa pencerede ağırlıklı son 4 saat, uzunda iki haftalık geçmişten saat-hafta profili; healthy/at_risk/over, `exhausts_at`), `--plan claude=pro\|max-5x\|max-20x,copilot=pro\|pro-plus\|max\|business\|enterprise` ile `derived` plan tahmini (ölçülen pencere kalibre eder, 8 günlük geçmiş tavanı yalnız yükseltir, fiyatı bilinmeyen pencere çıkar), Claude alt ajan (sidechain) saati kullanıcının medyan ajan saatinin 4 katıysa `burst`, son 20 oturum `recent_sessions` (id'siz). QuotaDeck testlerinin Go karşılıkları (31 test). Şema Go, Swift, Python, API.md ve fixture'da. Uygulamalarda plan seçici ve `--plan` geçişi Faz 6'da |
| 6 | Bitti (macOS): `UsageCore/LimitBoard` yerel ölçümü, ağ kotasını ve plan tahminini pencere başına tek karta indirir (öncelik: ölçülen > ağ > tahmin > eski). Panelde limitler artık ağ kotası kapalıyken de görünür; kartta yüzde, sıfırlanma geri sayımı, `canlı`/`tahmini`/`eski` rozeti ve hız satırı (`→ %78 sıfırlanınca`, `Cmt 18:45 dolar`). Alt ajan patlaması kartı. Menü çubuğu metnine "En dolu limit" (ipucunda araç ve pencere). Ayarlar > Panel: Claude ve Copilot plan seçici (`--plan`), limit uyarıları (okunan pencerede %80 ve %100, pencere başına bir kez). Son oturumlar listesi Faz 9 panosunda. Windows/Linux Faz 10'da |
| 7 | Bitti (macOS): yeni Swift paketi `app/Packages/MacMonitor`, QuotaDeck `sysmon` mantığının yeniden yazımı. CPU (çekirdek ve küme başına, Apple adlarıyla: Efficiency/Super/Performance), bellek (Activity Monitor gibi: uygulama + kalıcı + sıkıştırılmış, takas, basınç), birimler, disk ve ağ hızı, süreçler (en meşgul ve en büyük 50; yalnız pano için), GPU, SMC sıcaklıkları (anahtar önekiyle aile; SMC açılmazsa HID), fan devri (yalnız okuma), güç (SMC `PSTR` + IOReport), NVMe SMART, sağlık skoru (0–100). Örnekleme yalnız gerektiğinde: panel açıkken 2 sn, menü çubuğu sıcaklığı için 10 sn, ikisi de kapalıyken hiç (pano 1 sn, Faz 9). Bu Mac'te tur başına ~3 ms CPU, süreçlerle ~7 ms. Değerler top/df ile tutarlı (kalıcı 4771 MB ↔ 4766M, sıkıştırılmış 10,9 GB ↔ 11G, disk 1330/1862 GB ↔ df). M6'da IOReport'ta CPU enerji kanalı yok, bellek sensörü yok: ikisi de "—" (tahmin yok). Panelde katlanabilir Mac bölümü (CPU · Bellek · Sıcaklık · Disk karoları, sağlık rozeti, ağ/fan/güç/GPU satırı); Ayarlar'da "Mac bölümü" ve "Metnin önünde CPU sıcaklığı" (`48° · $1,20`). QuotaDeck testlerinin Swift karşılıkları (32 test, M6 SMC anahtar fixture'ı dahil). `licenses/README.md`: macmon ve Stats atfı. Uyarılar ve 7 günlük geçmiş Faz 9'da |
| 8 | Bitti (çekirdek + macOS): `core/internal/docker` (QuotaDeck `docker.rs` yeniden yazımı) yalnız `docker info`, `ps -a`, `stats --no-stream` (yalnız çalışan konteyner varken) ve `system df` çağırır; durumlar `not_installed` / `not_running` / `running`, Compose projesine göre gruplama, sağlık, CPU ve bellek. `burnrate-core docker` komutu; fixture'lar `core/testdata/quotadeck/docker`, ortak çıktı `core/testdata/docker-v1.json` (Go altın testi yazar, Swift çözer). Windows'ta konsol penceresi gizli. macOS: `DockerMonitor` yalnız panel açıkken 15 sn'de bir sorar; panelde Docker kartı (sorunlu projeler önce, 5 satır + "n proje daha"), Docker kurulu değilse gizli; Ayarlar > Panel'de anahtar. Ev sunucusunun 67 konteynerinde (33 proje) doğrulandı. Windows/Linux arayüzü Faz 10'da |
| 9 | Bitti (macOS): **Pano** penceresi (panel altbilgisinde düğme, ⌘D; `--show-dashboard`). Sekmeler: Genel (dört dönem maliyeti, 26 haftalık harcama ısı haritası, uyarılar, limitler, Mac ve Docker özeti) · AI (dönem seçici, maliyet + harcama grafiği, araç tablosu: token/girdi/çıktı/önbellek/aktif/oturum/üst model/pay, projeler, son oturumlar, CSV/JSON dışa aktarma) · Mac (çekirdek başına CPU, bellek dökümü, tüm sensörler, fan, güç, diskler, SMART, ağ, CPU/belleğe göre süreçler, 7 günlük CPU/bellek/sıcaklık grafikleri) · Docker (projeye göre konteyner tablosu, disk kullanımı, kurulu değil/çalışmıyor ekranları). Pano açıkken Mac 1 sn (süreçlerle), Docker 5 sn. `SystemHistory` 5 dakikada bir nokta, 7 gün, `~/Library/Application Support/Burnrate/system-history.json`. Uyarılar: CPU > 90°, < 20 GB boş, kritik bellek, sağlıksız konteyner; aynı uyarı en fazla 30 dakikada bir (UserDefaults). Uyanık Tut: `IOPMAssertion` (boşta uyku yok, çıkışta bırakılır). Ayarlar > Panel'de Uyarılar ve 7 günlük geçmiş anahtarları |
| 9b | Bitti (macOS): panelde **sekmeler** (Genel · Claude · Codex · Antigravity; fare veya ⌘1–4). Panel o an çalışan aracın sekmesiyle açılır (Ayarlar > Panel > "Çalışan araçla aç"). Araç sayfası: tek cümle durum, pencere başına kalan yüzde ve geçen süreye göre tempo işareti ("tempodan %12 önde", "bu hızla ~14:20 biter"), Bugün / bu pencere / 30 gün, 30 günlük harcama, son 4 pencere (çekirdek `windows[].spend` ve ağ kotası için `quota_spend`: 15 dk dilimlerden API fiyatıyla) ve aracın son oturumları; Antigravity'de modeller. Windows/Linux Faz 10'da |
| 9c | Bitti (macOS): sekmeler yazı genişliğine göre (Genel seçili değilken yalnız simge); sekme geçişinde panel yukarıdan yeniden açılmıyor, üst kenar sabit, yalnız alt kenar büyüyüp küçülüyor; ekrana sığmayan sayfa üst/alt sabit kalarak kayıyor; panel 360 pt; limitler 3'lü, Mac şeridi 4'lü; oturumlar 3 + ok ile en çok 10; Ayarlar > Düzen: kutuları sürükle-bırak sırala, − ile kaldır, + ile ekle (iPhone ana ekranı gibi); Docker varsayılan kapalı. Windows/Linux Faz 10'da |
| 9d | Bitti (macOS): Genel'de limitler araç başına tek kutu (Claude · Codex · Antigravity, pencereler kutu içinde çubuk; tıklayınca aracın sekmesi); kaydırma çubuğu gizli (titreme buydu); Mac şeridi 3'lü tek satır (fan güç kutusunda); sekmelerde gerçek logolar (LobeHub Icons, MIT), Dock gibi büyüme ve isim baloncuğu; başlıkta panelin kendi rakamlarını yazan küçük terminal. Windows/Linux Faz 10'da |
| 9e | Bitti (macOS): Codex logosu Codex uygulamasının bulut simgesi; sıcaklıklar en sıcak sensör yerine CPU/GPU ortalaması (Mole ile aynı yöntem; en sıcak değer ipucunda); disk boşu Finder gibi (temizlenebilir alan dahil, ondalık TB); limit kutusunda 'kullanıldı' etiketi ve ipucunda kalan yüzde; AI panosu hizalı (eş boy kutular, sağa yaslı sayı sütunları, logolu Tools tablosu, Ana klasör adı, 8 son oturum) |
