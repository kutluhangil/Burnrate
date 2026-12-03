# UsageAI Bar · Linux: sanal makinede kurulum ve test (Gemini için)

Bu klasör, UsageAI Bar'ın Linux sürümünü VMware Fusion'daki sanal makinelerde kurup denemek
için hazırlandı. Okuyan bir yapay zekâ ajanı (Gemini) ya da Kutluhan adım adım izleyebilir.
Windows belgeleri ayrı klasörde: `docs/windows/`.

## Neyi, hangi sırayla yapacaksın

| Dosya | Ne için |
|---|---|
| [01-ubuntu-vm.md](01-ubuntu-vm.md) | Ubuntu 26.04 LTS (ARM64) sanal makinesi, masaüstünü (GNOME mi KDE mi) anlama |
| [02-arch-vm.md](02-arch-vm.md) | Arch Linux ARM (aarch64) ve Arch Linux (x86_64) sanal makinesi |
| [03-kurulum.md](03-kurulum.md) | Uygulamayı kurma: hazır paket (.deb, PKGBUILD) ya da depodan derleme |
| [04-test-listesi.md](04-test-listesi.md) | Denenecek her şey, beklenen sonuçlarla |
| [05-sorun-giderme.md](05-sorun-giderme.md) | Tepsi simgesi görünmüyor, pencere açılmıyor gibi sorunlar |
| [rapor-sablonu.md](rapor-sablonu.md) | Bittiğinde doldurulacak rapor |

## Kısa harita

- **Uygulama:** `linux/` klasöründeki Python + GTK 4 + libadwaita uygulaması. Verileri, Go ile
  yazılmış `usageai-core` okur (paketin içinde gelir). Uygulama yalnız yerel kayıtları okur.
- **Paketler:**
  - Ubuntu/Debian: `usageai-bar_<sürüm>_amd64.deb` (Intel/AMD) ve `usageai-bar_<sürüm>_arm64.deb` (ARM).
  - Arch: `linux/packaging/arch/PKGBUILD`. Aynı dosya x86_64 ve aarch64'te `makepkg -si` ile derlenir.
- **Mimari:** Apple Silicon Mac'teki VMware Fusion yalnız ARM konuk çalıştırır, yani VM'ler
  **arm64 / aarch64** olur. Intel bilgisayarda (Kutluhan'ın arkadaşı) aynı adımlar **amd64 / x86_64** ile yapılır.

## Kurallar (ajan için)

1. Her komutun **nerede** çalışacağı yazılıdır: `[VM]` sanal makinenin terminali, `[Mac]` ana makine.
   Karıştırma.
2. Kayıtlardaki istem/yanıt metnini açıp okuma, kimlik dosyalarını (`auth.json`,
   `.credentials.json`, `oauth_creds.json`) açıp okuma, kopyalama, değiştirme.
3. "Limitler" testinde gerçek hesapla giriş yapılmaz. O test, oturum yokken uygulamanın sessiz
   kaldığını doğrular (bkz. 04).
4. Bir adım tutmazsa durma: [05-sorun-giderme.md](05-sorun-giderme.md)'ye bak, olmazsa rapora
   hata çıktısıyla yaz ve sonraki adıma geç.
5. Ekran görüntülerini `~/usageai-test/` klasörüne kaydet. Adlarını rapor şablonundaki gibi ver.
