# Test raporu

Burnrate Lite 1.0.0 (1), `io.github.kutluhangil.BurnrateLite`. Denetim: 2026-12-31, macOS 27.3, Xcode 27.3 (27C47), Swift 6.4.4, Go 1.27.5.

| Test | Sonuç |
|---|---|
| Go: `gofmt`, `go vet`, `staticcheck`, `go test -race ./...` | Geçti |
| Go: `govulncheck` | Önce 4 açık, 1.27.5 ile temiz |
| Go: bulanık test, 60'ar saniye | 57.037 + 14.985 + 175.311 girdi, hata yok |
| Swift: UsageKit | 132 test geçti (39 + 6 + 22 + 65) |
| Swift: Thread Sanitizer | 132 test, uyarı yok |
| Swift: Address Sanitizer | 132 test, hata yok (TEST-01 düzeltildikten sonra) |
| Swift: MacMonitor | 36 test geçti |
| `swiftlint --strict`, `l10n.py --check`, `licenses.py --check` | Geçti |
| Linux (Mac'te, GTK'sız) ve Windows | 41 test (14'ü atlandı); Windows geçti |
| `scripts/appstore-lite.sh` | Arşiv, denetimler, imzalı pkg: geçti. Yükleme yapılmadı |

Swift satır kapsamı: LiteUI %87,3, UsageCore %90,8. Zayıf yerler: `FolderAccess` %28, `ArenaView` %45, `AboutPanel`, `MenuPicture`, `WidgetFace` %0.
Go kapsamı (düzeltmelerden önce): ledger %80,6, engine %70,4, limits %88,2, lite-core %74,1, pricing %56,1.

## Bu denetimde eklenen testler

Yanıt vermeyen ağ, başarısız indirme, yazılamayan olay, geri gelen klasör, bozuk ve farklı sürüm kayıt, başarısız kayıt, yarım kalan geçici dosya,
imkânsız sayılar, bozuk tarihler, ileri tarihli önbellek, sürekli ölen çekirdek, pencere boyu, sahne titremesi, üç bulanık test.

## Gerçek pencerede denenen

Ad-hoc imzalı, ayrı kimlikli kopyada: açılış, Ayarlar penceresi, menüden kapatma, belleğin bırakılması.

## Elle denenecek

`RELEASE_RUNBOOK.md` adım 3. Otomatik arayüz testi yazılmadı: macOS arayüz testi gerçek fare ve klavyeyi kullanır.
