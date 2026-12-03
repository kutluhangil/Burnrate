# UsageAI Bar · Windows: sanal makinede kurulum ve test (Gemini için)

Bu klasör, UsageAI Bar'ın Windows sürümünü bir Windows 11 sanal makinesinde kurup denemek için
hazırlandı. Okuyan bir yapay zekâ ajanı (Gemini) ya da Kutluhan adım adım izleyebilir.
Linux belgeleri ayrı klasörde: `docs/linux/`.

## Neyi, hangi sırayla yapacaksın

| Dosya | Ne için |
|---|---|
| [01-windows-vm.md](01-windows-vm.md) | Windows 11 sanal makinesi: Apple Silicon'da ARM64, Intel bilgisayarda x64 |
| [02-kurulum.md](02-kurulum.md) | Kurucu (`-setup.exe`) ya da taşınabilir zip; deneme kayıtları |
| [03-test-listesi.md](03-test-listesi.md) | Denenecek her şey, beklenen sonuçlarla |
| [04-sorun-giderme.md](04-sorun-giderme.md) | Simge yok, pencere boş, SmartScreen uyarısı gibi sorunlar |
| [rapor-sablonu.md](rapor-sablonu.md) | Bittiğinde doldurulacak rapor |

## Kısa harita

- **Uygulama:** `windows/` klasöründeki Go + Wails v3 tepsi uygulaması. Panel, Windows'un kendi
  WebView2 bileşeninde çizilir (Windows 11'de hazır gelir). Verileri `usageai-core.exe` okur,
  uygulamanın yanında gelir. Yalnız yerel kayıtlar okunur.
- **Dosyalar** (sürüm sayfasında ya da Mac'te `dist/windows/`):
  - `UsageAI-Bar-<sürüm>-windows-arm64-setup.exe` ve `…-arm64.zip`: ARM (Apple Silicon'daki VM).
  - `UsageAI-Bar-<sürüm>-windows-amd64-setup.exe` ve `…-amd64.zip`: Intel/AMD (Kutluhan'ın arkadaşı).
- **Kurulum yeri:** yönetici izni istemez, `%LOCALAPPDATA%\Programs\UsageAI Bar`. Ayarlar
  `%APPDATA%\UsageAI-Bar`, defter `%LOCALAPPDATA%\UsageAI-Bar`.
- **İmza:** dosyalar henüz kod imzalı değil, Windows SmartScreen uyarı verir. Bu beklenen bir
  durum; nasıl geçileceği 02'de.

## Kurallar (ajan için)

1. Her komutun **nerede** çalışacağı yazılıdır: `[VM]` Windows'ta PowerShell, `[Mac]` ana makine.
   Karıştırma. PowerShell'i yönetici olarak açma, gerek yok.
2. Kayıtlardaki istem/yanıt metnini açıp okuma; kimlik dosyalarını (`auth.json`,
   `.credentials.json`, `oauth_creds.json`) açıp okuma, kopyalama, değiştirme.
3. "Limitler" testinde gerçek hesapla giriş yapılmaz. O test, oturum yokken uygulamanın sessiz
   kaldığını ve hiçbir tarayıcı açmadığını doğrular (bkz. 03).
4. Bir adım tutmazsa durma: [04-sorun-giderme.md](04-sorun-giderme.md)'ye bak, olmazsa rapora
   hata çıktısıyla yaz ve sonraki adıma geç.
5. Ekran görüntülerini `%USERPROFILE%\usageai-test\` klasörüne kaydet (`Win+Shift+S`, sonra
   Paint'e yapıştırıp kaydet ya da Ekran Alıntısı Aracı'nın kaydet düğmesi).
