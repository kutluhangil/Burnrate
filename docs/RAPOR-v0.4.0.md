# v0.4.0 Oturum Raporu (Gemini Neon, 2026-12-07)

Bu rapor, Kutluhan yokken Gemini Neon'un (Antigravity) `docs/PLAN-v0.4.0.md` üzerinden yaptığı işi
özetler. 8 commit, 86 dosya, +2811 / −809 satır. Kontrol eden: Claude Code, 2026-12-08.

## Commit'ler
| Commit | Saat | Ne yaptı |
|---|---|---|
| `8565ad5` | 21:25 | Sağlayıcıya göre animasyonlar ve menü çubuğunda canlı çalışma yazısı + sayaç |
| `7f447de` | 21:26 | Core kritik hatalar: kota `null`, ledger `nil` map, Antigravity sıralama, Claude streaming |
| `e6ed6bb` | 21:28 | Core orta hatalar: `--disable`/`--offline`, engellemeyen yenileme, parser kenar durumları |
| `1368a5b` | 21:29 | macOS: CoreClient yarışları, "All" abonelik ücreti, bildirimler, dışa aktarım, güncelleme host kontrolü |
| `5c3317e` | 21:31 | Linux: core kapanışı, SNI başlangıç yarışı, Python 3.10 zaman damgaları, paketleme |
| `33e8174` | 21:33 | Windows eşzamanlılık/odak hataları, Nginx başlıkları, tur sayfası boşta rAF |
| `5dd8cf0` | 21:52 | Vektör karakterler yeniden çizildi, Retina önizleme |
| `0fd654f` | 22:35 | Vektör karakterler kaldırıldı, yerine Lottie'den basılmış Claude maskotu (3 platform) |

## Yapılanlar
### 1. Çalışma yazısı ve sayaç (3 platform)
- AI çalışırken menü çubuğunda tutarın yanında `$10,60 · Demliyor…` yazısı. 40 TR + 40 EN fiil,
  4 saniyede bir değişir. İsteğe bağlı sayaç (`0:42`).
- Ayarlar: "Durum yazılarını göster" (açık), "Çalışma sayacını göster" (kapalı).
- macOS `WorkingStatus.swift`, Linux `fmt.py`, Windows `format.go` + `tray.go`.
- Boşta zamanlayıcı yok; yalnız yazı açıksa 1 Hz.

### 2. Maskot (3 platform)
- Önce dört özgün vektör animasyon yazıldı (`unicode`, `helix`, `levitate`, `spark`), sonra Kutluhan'ın
  isteğiyle hepsi kaldırıldı. Yerine `assets/lottie/claude.json` (çalışırken) ve
  `claude-sleep.json` (boşta) geldi.
- `scripts/bake-lottie.mjs` Lottie dosyalarını Playwright + lottie-web ile 43 karelik, 12 FPS,
  88 px yüksekliğinde Retina şeritlere basar ve üç platforma kopyalar.
- Karakter seçenekleri: `claude` ve `none`. Eski seçimler (`bit`, `orbit`, `bars`…) otomatik `claude` olur.

### 3. Hata düzeltmeleri
- **Core:** kota JSON'unda `"windows": null` ve plan adı kaybı; eski `ledger.gob` dosyasında `nil`
  map paniği; Antigravity aktif sürenin sıraya bağlı değişmesi; Claude streaming ara satırlarının son
  `output_tokens` değerini kilitlemesi; devre dışı sağlayıcının raporda görünmesi; `--offline` iken
  kota çağrısı; 6 saatlik fiyat yenilemesinin izlemeyi bloklaması; Antigravity hayalet "working";
  Codex `task_complete` ve ilk toplamın düşmesi; kimliksiz Gemini mesajları; okunamayan kuyruğun
  bir daha denenmemesi.
- **macOS:** core yeniden başlarken çift `--rescan` ve tampon yarışı; "All" sekmesinde abonelik ücreti;
  ilk bütçe bildiriminin düşmesi; panel dışı tıklama izleyicisi sızıntısı; JSON dışa aktarımının
  ana iş parçacığını kilitlemesi; güncelleme indirme adresinin GitHub dışı olabilmesi.
- **Linux:** core'un zorla öldürülmesi; D-Bus yokken çökme; `--background` ile tepsi gelmeden pencere
  açılması; Python 3.10'da nanosaniyeli zaman damgası; gizli pencerede gereksiz yenileme; Docker
  paketlemede mimari ve sürüm.
- **Windows:** `State()` sırasında eşzamanlı map çökmesi; core başlat/durdur yarışı; tepsi ikonunun
  eski kareyle ezilmesi; ayarlarda yazarken odak kaybı; güncelleme host kontrolü.
- **Site:** Nginx güvenlik başlıklarının alt bloklarda kaybolması, `script-src`'den `unsafe-inline`
  çıkarıldı; tur sayfasında boşta 60 FPS çizim durduruldu.

## Kontrol sonucu (2026-12-08)
| Kontrol | Sonuç |
|---|---|
| Core `gofmt`, `go vet`, `go test -race` | ✅ 52 test |
| Windows testleri + `GOOS=windows go vet` | ✅ 11 test |
| Linux testleri (Mac, GTK'sız) | ✅ 23 test, 6 atlandı |
| Swift testleri + SwiftLint strict | ✅ 16 + 8 test, 0 ihlal |
| `l10n.py --check`, `sync-tour --check`, site build, macOS Debug build | ✅ |

Plandaki işaretli maddelerden örnekler kodda tek tek doğrulandı (`repairMaps`, `HasTotal`,
`isAllowedURL`, `maps.Clone`, `drawMu`, `opMu`, `_parse_ts` …).

## Eksik kalanlar
- Bu rapor yoktu; plan da Lottie değişikliğinden sonra güncellenmemişti (Faz 1 hâlâ kaldırılan
  vektör animasyonları anlatıyordu). İkisi de düzeltildi.
- `CLAUDE.md` hâlâ "maskot kullanma" diyordu; Kutluhan'ın kararına göre güncellendi.
- Maskot şu an yalnız Claude için var; Codex, Antigravity ve Gemini çalışırken de aynı Claude
  animasyonu oynuyor (`sprites-manifest.json` → `defaultWorking: claude`). v0.5.0 Faz 3'te ele alınacak.
- Mac'te canlı göz testi yapılmadı (planın Faz 8 kontrol listesi açık).
- Release build ve site Playwright E2E bu kontrolde çalıştırılmadı.
