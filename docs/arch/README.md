# UsageAI Bar · Arch Linux: fork, kurulum ve test (arkadaş için)

Selam! UsageAI Bar, Claude Code, Codex, Antigravity ve Gemini CLI'ın diskteki kayıtlarını okuyup
kullanılan token'ı, API fiyatıyla tutarını ve harcanan süreyi sistem tepsisinde gösteren küçük bir
uygulama. macOS ve Ubuntu'da denendi; **Arch Linux'ta henüz kimse denemedi.** Bu klasör onun için.
Kendi bilgisayarında (ya da bir sanal makinede) kur, dene, sonucu bildir. Kod değiştirmen gerekmez;
bir hatayı düzeltmek istersen fork'unda düzeltip pull request açabilirsin.

Diğer klasörler (`docs/linux/` Ubuntu, `docs/windows/` Windows) seni ilgilendirmez.

## Sıra

| Dosya | Ne için |
|---|---|
| [01-arch-kurulum.md](01-arch-kurulum.md) | Arch makinesi (x86_64; ek: Apple Silicon'da Arch Linux ARM) ve tepsi simgesi |
| [02-kurulum.md](02-kurulum.md) | Fork, `PKGBUILD` ile kurulum, deneme kayıtları |
| [03-test-listesi.md](03-test-listesi.md) | Denenecek her şey, beklenen sonuçlarla |
| [04-sorun-giderme.md](04-sorun-giderme.md) | Sık sorunlar |
| [rapor-sablonu.md](rapor-sablonu.md) | Bittiğinde doldurulacak rapor |

## 0. Fork

1. GitHub'da <https://github.com/kutluhangil/UsageAI-Bar> → sağ üstte **Fork** → **Create fork**.
2. Arch'ta:

   ```bash
   sudo pacman -S --needed git base-devel go
   git clone https://github.com/<senin-kullanici-adin>/UsageAI-Bar.git ~/UsageAI-Bar
   cd ~/UsageAI-Bar
   git remote add upstream https://github.com/kutluhangil/UsageAI-Bar.git
   ```

   Kutluhan bir düzeltme gönderirse güncellemek için: `git pull upstream main`.

## Uygulama nerede durur?

Penceresi yoktur; sistem tepsisinde (KDE'de panelin sağında, GNOME'da üst çubuğun sağında, saatin
yanında) piksel bir robot simgesi olarak durur. Sol tık turuncu-siyah pencereyi açar, sağ tık menü.

## Sonucu bildirme

- **Rapor:** [rapor-sablonu.md](rapor-sablonu.md)'yi doldur. Ana depoda bir **issue** aç
  (<https://github.com/kutluhangil/UsageAI-Bar/issues/new>, başlık: `Arch test raporu 0.3.0`) ve
  raporu yapıştır, ekran görüntülerini sürükle. Ya da dosyayı doğrudan Kutluhan'a gönder.
- **Düzeltme (isteğe bağlı):** fork'unda bir dal aç, düzelt, `cd core && go test ./...` geçsin,
  ana depoya pull request aç. Açıklamaya hangi test maddesini düzelttiğini yaz.

## Kurallar (sen ya da AI ajanın için)

1. Kayıtlardaki istem/yanıt metnini açıp okuma. Kimlik dosyalarını (`auth.json`,
   `.credentials.json`, `oauth_creds.json`) açma, kopyalama, değiştirme, rapora koyma.
2. "Limitler" testinde gerçek hesapla giriş yapılmaz (03, bölüm D).
3. Rapora kendi kayıtlarından proje adı ya da tutar koymak istemiyorsan deneme kayıtlarıyla
   (02) test et; ekran görüntüleri de onlardan olsun.
4. Bir adım tutmazsa [04-sorun-giderme.md](04-sorun-giderme.md)'ye bak; olmazsa hata çıktısıyla
   rapora yaz, sonraki adıma geç.
5. Ekran görüntüleri `~/usageai-test/` klasörüne.
