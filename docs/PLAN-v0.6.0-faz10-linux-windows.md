# Faz 10: Windows ve Linux'u DotTiles'a geçirme

> Bu plan `docs/PLAN-v0.6.0-quotadeck-dottiles.md`'nin 10. fazını alt fazlara böler. macOS'ta biten 1–9e
> fazlarının içeriği (DotTiles görünümü, limitler, sekmeler, düzen, Docker) Windows ve Linux'a gelir.
> Mac izleme yalnız macOS'ta kalır (IOKit/SMC Windows ve Linux'ta yok); Pano penceresi de bu fazın dışında.

## 1. Araştırma özeti (2026-12-10)

| Konu | Windows 11 | Linux (GNOME, KDE) |
|---|---|---|
| Panelin açıldığı yer | Tepsi simgesinin üstünde, görev çubuğuna yapışık açılır pencere. Wails v3 `AttachWindow` simgeye ortalar, sol tık açar/kapar. | SNI tepsi simgesi (AppIndicator, KDE). Wayland'de pencere konumlanamaz; panel normal bir pencere olarak açılır, başlık çubuğu sistemin düzenini izler. |
| Köşe ve malzeme | Üst düzey kaplar ve açılır pencereler 8 px yuvarlak; açılır pencere geçici arayüzdür (Acrylic). Biz kum zemini kendimiz çizeriz, Mica/Acrylic gerekmez. | libadwaita pencereleri 12 px; tema açık/koyu, biz tek tema (kum) çizeriz. |
| Kapatma düğmeleri | Ana pencerede başlık 32 px, düğmeler sağda (küçült, büyüt, kapat), sistem simgeleri. Tepsi açılır penceresinde başlık ve düğme yok: odak kaybı ya da Esc kapatır. | `AdwHeaderBar` düğmeleri sistem ayarından alır (`gtk-decoration-layout`): GNOME'da yalnız sağda kapat, bazı dağıtımlarda solda. Biz yerlerini sabitlemeyiz. |
| Ayarlar | Windows Ayarlar uygulaması gibi solda dikey gezinme, sağda kartlar; sistem başlık çubuğu. | `AdwPreferencesDialog` düzeni: sayfalar (simge + ad), içinde gruplanmış satırlar. Biz kum zemin ve siyah cam kartlarla çizeriz. |
| Sağ tık menüsü | Yerel Win32 bağlam menüsü (Wails menüsü): Aç, Ayarlar, Yenile, Çık. | DBusMenu (SNI): aynı öğeler. |
| Kurulum | NSIS sihirbazı; DotTiles görselleri Faz 3'te koddan üretildi. İlk açılışta karşılama. | `.deb` ve PKGBUILD'in kurulum ekranı yok; ilk açılışta karşılama penceresi. AppStream ekran görüntüleri güncellenir. |
| Kısayollar | Ctrl (⌘ yerine), Esc kapatır. | Ctrl, Esc kapatır. |

Kaynaklar: Microsoft "Geometry in Windows 11", "Title bar design", "Materials in Windows 11"; Wails v3
"System tray" ve "Frameless windows" belgeleri; libadwaita `AdwHeaderBar`, `AdwPreferencesDialog`,
"Migrating to adaptive dialogs".

## 2. Tasarım kararları

1. **Panelin içi üç platformda aynı:** kum zemin ve renk lekeleri, siyah cam karolar, nokta matris rakamlar,
   logolu sekmeler (Genel · Claude · Codex · Antigravity), Genel'de araç başına tek limit kutusu, başlıkta
   küçük terminal. macOS'ta neyse o.
2. **Çerçeve platforma göre:** Windows'ta tepsiye yapışık, 8 px köşe, başlıksız; Linux'ta `AdwHeaderBar`'lı
   pencere, düğmeler sistem düzeninde. macOS'taki menü çubuğu açılır penceresi taklit edilmez.
3. **Ayarlar ayrı pencere:** Windows'ta sistem başlık çubuğu + solda gezinme; Linux'ta Adw tercih düzeni.
   Sekmeler macOS ile aynı: Genel, Panel, Düzen, Para, Araçlar, Karakter (+ Güncellemeler Genel'de).
4. **Düzen düzenleyicisi** (kutuları sürükle, gizle) Windows'ta HTML sürükle-bırak, Linux'ta yukarı/aşağı
   ve gizle düğmeleri (GTK4'te sürükle-bırak da var, erişilebilir düğmeler her zaman bulunur).
5. **Limitler:** çekirdeğin `limits` alanı; Claude durum satırı için İzin ver / Geri al
   (`burnrate-core statusline install|uninstall|status`), canlı kota isteğe bağlı ve kapalı.
6. **Docker:** `burnrate-core docker`, yalnız panel açıkken 15 sn'de bir; varsayılan gizli.
7. **Logolar:** `app/Packages/UsageKit/Sources/UsageUI/Resources/logo-*.png` iki platforma kopyalanır
   (`scripts/sync-logos.sh`), lisans notu aynı.

## 3. Alt fazlar

| Alt faz | İş | Bitti sayılır |
|---|---|---|
| **10a** | Windows web tasarım takımı: DotTiles CSS (kum, lekeler, cam karo), nokta matris rakam (SVG), sayarak gelme, logolar, sekme çubuğu | Playwright ekran görüntüsü |
| **10b** | Windows paneli: başlık + terminal + durum, sekmeler, dönem seçici, Genel kutuları (`panelOrder`/`hiddenTiles`), araç sayfaları, oturumlar (3 → 10), Docker kutusu, alt çubuk; 8 px köşe, Esc/odak kaybı kapatır | Sahte veriyle görüntüler, `go test` |
| **10c** | Windows Go tarafı: State'e limitler, durum satırı durumu, Docker; çekirdek bayrakları (`--quotas` yalnız canlı kota açıkken); tercihlere `panel_order`, `hidden_tiles`, `open_on_tool`; durum satırı kur/geri al | `go vet`, `go test -race` |
| **10d** | Windows Ayarlar penceresi (sistem başlığı, solda gezinme) + Düzen düzenleyicisi + ilk açılış karşılaması | Görüntüler, testler |
| **10e** | Site turu: yeni Windows arayüzü tura senkronlanır; tur köprüsü Bit yerine karakter şeridini çizer, bölümler yeni panele göre (Genel, araç sekmesi, limitler, düzen, Docker, ayarlar); macOS/Windows/Linux çerçeveleri | Site derlemesi, E2E, deploy |
| **10f** | Linux teması ve paneli: `theme.py` kum + cam karo CSS'i, Cairo nokta matris, logolu sekmeler, Genel kutuları, araç sayfaları, Docker, limitler | GTK testleri (sunucu Docker'ı) |
| **10g** | Linux Ayarlar (Adw tercih düzeni, kum zemin), Düzen, durum satırı İzin ver/Geri al, karşılama penceresi, AppStream görüntüleri | GTK testleri, `.deb` derlemesi |
| **10h** | Windows derlemesi (zip + kurucu, x64/ARM64), Linux `.deb`, belgeler (README, CLAUDE.md, test rehberleri), VM kontrol listesi | Derlemeler, Kutluhan'ın VM kontrolü |

Her alt faz sonunda ekran görüntüsü ve kısa rapor; commit ve push her faz sonunda (0.6.0 için onaylı).
Windows ve Linux'u gerçek makinede çalıştırmak Kutluhan'ın VM'sinde olur (`docs/windows/`, `docs/linux/`).

## Durum (10 Aralık 2026)

- **10e** bitti: site turu Windows paneliyle, canlı.
- **10f** bitti: Linux DotTiles paneli (`board.py` mantık, `ui/theme.py`, `ui/widgets.py` nokta matris ve
  çubuklar, `ui/window.py` başlık + terminal + sekmeler + karolar + araç sayfaları, Docker 15 sn'de bir
  yalnız pencere açıkken, %80/%100 limit uyarıları, tepsi karesi 2/6'da bir).
- **10g** bitti: 7 sayfalık Ayarlar, Düzen (↑ ↓ − +), durum satırı İzin ver / Geri al, planlar, 4 adımlı
  karşılama, AppStream görüntüleri (`docs/media/linux-*.png`, `--target screenshots` ile üretilir).
- **10h** bitti: `dist/windows/` (x64 + ARM64 zip ve kurucu), `dist/linux/` (amd64 + arm64 `.deb`),
  sürüm 0.6.0, README, CLAUDE.md, VM listeleri. Kalan: Kutluhan'ın VM kontrolü ve yayın.
