# UsageAI Bar · Ubuntu: sanal makinede kurulum ve test

Bu klasör, UsageAI Bar'ın Linux sürümünü **Ubuntu** sanal makinesinde (VMware Fusion) kurup
denemek içindir. Okuyan bir yapay zekâ ajanı (Gemini) ile Kutluhan birlikte izler.
Windows belgeleri `docs/windows/`, Arch Linux belgeleri `docs/arch/` klasöründe; bunlara bakma.

## Sıra

| Dosya | Ne için |
|---|---|
| [01-ubuntu-vm.md](01-ubuntu-vm.md) | Ubuntu 26.04 LTS (ARM64) sanal makinesi, tepsi eklentisi |
| [02-kurulum.md](02-kurulum.md) | Hazır `.deb` paketini kurma; deneme kayıtları |
| [03-test-listesi.md](03-test-listesi.md) | Denenecek her şey, beklenen sonuçlarla |
| [04-sorun-giderme.md](04-sorun-giderme.md) | Tepsi simgesi yok, pencere açılmıyor gibi sorunlar |
| [rapor-sablonu.md](rapor-sablonu.md) | Bittiğinde doldurulacak rapor (`~/usageai-test/rapor.md`) |

## Uygulama nerede durur?

UsageAI Bar bir **tepsi uygulamasıdır**. Ubuntu'da (GNOME) ekranın **en üstündeki çubuğun sağ
tarafında**, saat ve ses/ağ simgelerinin yanında piksel bir robot simgesi olarak durur; yanında
bugünün tutarı yazabilir. Simgeye sol tıklayınca turuncu-siyah pencere açılır, sağ tıklayınca
menü gelir. GNOME bu simgeyi Ubuntu'nun **AppIndicators** eklentisiyle gösterir (01'de kontrol).

## Kısa harita

- **Uygulama:** Python + GTK 4 + libadwaita. Verileri paketle gelen `usageai-core`
  (`/usr/lib/usageai-bar/usageai-core`) okur. Yalnız yerel kayıtlar okunur.
- **Paket:** `usageai-bar_0.3.0_arm64.deb` (Apple Silicon'daki VM) ya da `_amd64.deb` (Intel).
  Sürüm sayfası: <https://github.com/kutluhangil/UsageAI-Bar/releases/tag/v0.3.0>.
- **Desteklenen:** Ubuntu 24.04 LTS ve sonrası (26.04 LTS önerilen).

## İş bölümü

- **Ajan (Gemini):** terminal komutlarını çalıştırır, çıktıları okur, raporu yazar.
- **Kutluhan:** ekrana bakıp tıklama gereken adımları yapar (tepsi simgesine tıklamak,
  animasyona bakmak, ekran görüntüsü almak). Ajan bu adımlarda durur, Kutluhan'a ne yapacağını
  tek cümleyle söyler, gördüğünü sorar ve cevabı rapora yazar.

## Kurallar (ajan için)

1. Komutların yanında nerede çalışacağı yazar: `[VM]` Ubuntu terminali, `[Mac]` ana makine.
   `[Mac]` adımlarını kendin yapma, Kutluhan'a söyle.
2. Kayıtlardaki istem/yanıt metnini açıp okuma. Kimlik dosyalarını (`auth.json`,
   `.credentials.json`, `oauth_creds.json`) açma, kopyalama, değiştirme.
3. "Limitler" testinde gerçek hesapla giriş yapılmaz. Test, oturum yokken uygulamanın sessiz
   kaldığını doğrular (03, bölüm D).
4. Bir adım tutmazsa durma: [04-sorun-giderme.md](04-sorun-giderme.md)'ye bak; olmazsa rapora
   hata çıktısıyla yaz ve sonraki adıma geç.
5. Ekran görüntüleri `~/usageai-test/` klasörüne, rapordaki adlarla.
6. Depoda hiçbir dosyayı değiştirme, commit atma. Sadece kur, dene, raporla.
