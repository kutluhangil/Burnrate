# Benim yapacaklarım (Kutluhan)

Son yayımlanan sürüm v0.5.0. v0.6.0 (DotTiles üç platformda) kodda bitti; derlemeler `dist/` altında,
VM kontrolünden sonra yayımlanacak.
Site `https://burnrate.kutluhangil.dev` yayında. Kod tarafında yapılabilecek her şey yapıldı;
aşağıdakiler yalnız senin (veya arkadaşının) yapabileceği işler. Sıra önem sırasıdır.

## 0. v0.6.0: VM kontrolü, sonra yayın

Derlemeler hazır (10 Aralık 2026): `dist/windows/` (x64 ve ARM64 için zip + kurucu), `dist/linux/`
(`burnrate_0.6.0_amd64.deb`, `_arm64.deb`). Windows ve Linux arayüzü baştan DotTiles oldu, bu yüzden
iki VM listesi de yeniden yazıldı: [`docs/linux/03-test-listesi.md`](linux/03-test-listesi.md),
[`docs/windows/03-test-listesi.md`](windows/03-test-listesi.md). Sürüm henüz GitHub'da olmadığı için
VM'de paketi `dist/`'ten kopyala (02-kurulum'daki indirme satırları yayından sonra çalışır).

Kontrol geçince bu projede bir Claude oturumuna "0.6.0'ı yayımla" de. O şunları yapar: macOS DMG,
`v0.6.0` etiketi, GitHub sürümü ve `SHA256SUMS`, `PKGBUILD` (`pkgver` + sha256), README'deki indirme
adları, `site/src/data/release.ts` ve site deploy.

## 0.5. v0.5.0 yayımlandı (8 Aralık 2026)

Commit + push, `v0.5.0` etiketi, GitHub sürümü (14 dosya), `PKGBUILD` sha256, site deploy, sunucudaki
eski `usageai-site` konteynerleri/image'ları/tüneli silindi, `/Applications/Burnrate.app` kuruldu.
Senden beklenen yalnız aşağıdakiler.

## 1. Testler

| Kim, nerede | Belge | Ne denenir |
|---|---|---|
| Sen, VMware Fusion'da Ubuntu (ARM) + Gemini | [`docs/linux/`](linux/README.md) | `burnrate_0.6.0_arm64.deb` |
| Sen, VMware Fusion'da Windows 11 (ARM) + Gemini | [`docs/windows/`](windows/README.md) | `…-windows-arm64-setup.exe`, tepsi (saatin yanı) |
| Arkadaşın, kendi Arch'ında (x86_64), fork'tan | [`docs/arch/`](arch/README.md) | `PKGBUILD` |

Her biri raporu doldurur. Raporu bu projede bir Claude oturumuna yapıştır: hataları o düzeltir.
Görsel adımlarda (simgeye tıklamak, animasyona bakmak) ajan durup sana sorar; sen bakıp cevap verirsin.

### Ubuntu VM'deki Gemini'ye ilk mesaj

```text
Sen bu Ubuntu sanal makinesinde Burnrate adlı Linux tepsi uygulamasını kurup test edeceksin.
Önce depoyu indir: sudo apt install -y git && git clone https://github.com/kutluhangil/Burnrate.git ~/Burnrate
Sonra ~/Burnrate/docs/linux/README.md dosyasını oku ve oradaki sırayla ilerle (01 → 02 → 03 → 04).
docs/windows ve docs/arch klasörlerine bakma.
Terminal komutlarını sen çalıştır. [Mac] etiketli adımları ve ekrana bakıp tıklamayı gerektiren
adımları (tepsi simgesine tıklamak, animasyonu izlemek, ekran görüntüsü) bana tek cümleyle söyle,
ne gördüğümü sor, cevabımı rapora yaz.
Kimlik dosyalarını (auth.json, .credentials.json, oauth_creds.json) ve kayıtlardaki konuşma metinlerini
açma; gerçek hesapla giriş yapma; depoda dosya değiştirme.
Bir adım tutmazsa 04-sorun-giderme.md'ye bak, olmazsa hatayı not edip devam et.
Sonunda docs/linux/rapor-sablonu.md'yi doldurup ~/burnrate-test/rapor.md olarak kaydet ve bana göster.
```

### Windows VM'deki Gemini'ye ilk mesaj

```text
Sen bu Windows 11 sanal makinesinde Burnrate adlı tepsi uygulamasını kurup test edeceksin.
Uygulamanın penceresi ve görev çubuğu düğmesi yok; görev çubuğunun sağında, saatin solundaki
bildirim alanında (gerekirse ^ okunun altında) robot simgesi olarak yaşar.
Önce belgeleri indir (PowerShell):
cd $env:USERPROFILE\Downloads; Invoke-WebRequest https://github.com/kutluhangil/Burnrate/archive/refs/heads/main.zip -OutFile src.zip; Expand-Archive .\src.zip -DestinationPath . -Force
Sonra Burnrate-main\docs\windows\README.md dosyasını oku ve oradaki sırayla ilerle (01 → 02 → 03 → 04).
docs\linux ve docs\arch klasörlerine bakma. PowerShell'i yönetici olarak açma.
PowerShell komutlarını sen çalıştır. [Mac] etiketli adımları ve ekrana bakıp tıklamayı gerektiren
adımları (tepsi simgesine tıklamak, paneli ve animasyonu izlemek, SmartScreen'i geçmek, ekran
görüntüsü) bana tek cümleyle söyle, ne gördüğümü sor, cevabımı rapora yaz.
Kimlik dosyalarını (auth.json, .credentials.json, oauth_creds.json) ve kayıtlardaki konuşma metinlerini
açma; gerçek hesapla giriş yapma; depoda dosya değiştirme.
Bir adım tutmazsa 04-sorun-giderme.md'ye bak, olmazsa hatayı not edip devam et.
Sonunda docs\windows\rapor-sablonu.md'yi doldurup %USERPROFILE%\burnrate-test\rapor.md olarak kaydet ve bana göster.
```

### Arkadaşına göndereceğin mesaj

```text
Selam! Burnrate'i Arch'ta denemeni rica ediyorum. https://github.com/kutluhangil/Burnrate
reposunu forkla; docs/arch/README.md her şeyi adım adım anlatıyor (fork, makepkg ile kurulum,
test listesi, rapor). Bitince raporu ana repoda "Arch test raporu 0.3.0" başlıklı bir issue olarak
aç ya da bana gönder. Bir AI ajanı kullanırsan ona şunu ver:
"~/Burnrate/docs/arch/README.md dosyasını oku ve sırayla uygula (01 → 02 → 03 → 04). Komutları
sen çalıştır, ekrana bakmayı ve tıklamayı gerektiren adımları bana sor. Kimlik dosyalarını ve
kayıtlardaki konuşma metinlerini açma, gerçek hesapla giriş yapma. Sonunda rapor-sablonu.md'yi
doldur."
```

## 2. Limitleri kendi makinende bir kez dene

VM'lerde gerçek oturum olmadığı için abonelik limitleri yalnız senin Mac'inde denenebilir.
Burnrate → Ayarlar → Panel → **Abonelik limitlerini göster**'i aç; Claude ve Codex çubukları
bir dakika içinde gelmeli (Antigravity yalnız Google girişi kayıtlıysa). Yanlış bir yüzde ya da sıfırlanma saati görürsen ekran görüntüsünü at.

## 3. Apple Developer ID (macOS'ta "Yine de aç" uyarısı kalksın)

Şu an uygulama ad-hoc imzalı; ilk açılışta sağ tık → Aç gerekiyor.

1. <https://developer.apple.com/programs/enroll/> → bireysel üyelik (yıllık 99 USD). Onay birkaç gün sürebilir.
2. Onay gelince Xcode → Settings → Accounts → hesabını ekle → **Manage Certificates → + → Developer ID Application**.
3. Uygulamaya özel parola: <https://account.apple.com> → Oturum Açma ve Güvenlik → Uygulamaya Özel Parolalar.
4. Terminalde bir kez (değerleri sen gir, bana yazma):

   ```bash
   xcrun notarytool store-credentials burnrate --apple-id <apple-id> --team-id <TEAM_ID>
   ```

5. Bana "Developer ID hazır, profil adı burnrate" de: `release-macos.sh`'ye imza + noter onayı +
   `stapler` (`xcrun notarytool submit --wait`, `xcrun stapler staple`) adımlarını eklerim, sonraki
   sürüm uyarısız açılır. Widget (WidgetKit) de bundan sonra gelir; uzantı imzası bunu gerektiriyor.

## 4. Windows kod imzası (isteğe bağlı)

İmzasız kurucu SmartScreen'de bir kez "Ek bilgi → Yine de çalıştır" ister; uygulama çalışır.
İmza istersen seçenekler (ikisi de kimlik doğrulaması ister, Türkiye'den uygunluğu başvururken gör):

- **Azure Artifact Signing** (eski adı Trusted Signing): aylık abonelik, bulutta imza. En kolay CI entegrasyonu.
- **Certum açık kaynak kod imzalama sertifikası**: yıllık, açık kaynak geliştiricilere indirimli; kart okuyucu ya da bulut anahtarı.

Birini alınca söyle, `build-windows.sh`'ye imza adımını eklerim.

## 5. Küçük işler

- Chrome'da önceki testlerden kalan Google giriş sekmelerini kapat.
- (İsteğe bağlı) AUR'a yayımlamak istersen AUR hesabı + SSH anahtarı aç; `PKGBUILD` hazır.
