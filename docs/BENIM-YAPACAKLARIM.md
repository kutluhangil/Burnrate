# Benim yapacaklarım (Kutluhan)

v0.2.0 yayımlandı. Kod tarafında yapılabilecek her şey yapıldı; aşağıdakiler yalnız senin
yapabileceğin işler. Sıra önem sırasıdır.

## 1. Sanal makine testleri (Gemini ile)

Her VM'e ilgili klasörü ver, Gemini sırayla uygulasın, sonunda `rapor-sablonu.md`'yi doldursun.
Raporu bu projede bir Claude oturumuna yapıştır: hataları o düzeltir.

| Nerede | Belge | Ne denenir |
|---|---|---|
| Senin Mac'in, VMware Fusion (ARM) | [`docs/linux/`](linux/README.md) | Ubuntu 26.04 ARM: `usageai-bar_0.2.0_arm64.deb` |
| Senin Mac'in, VMware Fusion (ARM) | [`docs/linux/02-arch-vm.md`](linux/02-arch-vm.md) | Arch Linux ARM: `PKGBUILD` (aarch64) |
| Senin Mac'in, VMware Fusion (ARM) | [`docs/windows/`](windows/README.md) | Windows 11 ARM64: `…-windows-arm64-setup.exe` |
| Arkadaşının Intel bilgisayarı | aynı belgeler, "x86_64 / Intel" bölümleri | Ubuntu amd64 `.deb`, Arch x86_64, Windows x64 kurucu |

Gemini'ye ilk mesaj olarak şunu yaz (klasörü değiştir):

```text
docs/windows/README.md dosyasını oku ve oradaki sırayla ilerle. [VM] etiketli komutları bu
makinede çalıştır, [Mac] etiketlileri bana söyle. Bir madde başarısız olursa not al ve devam et.
Sonunda rapor-sablonu.md'yi doldur.
```

## 2. Limitleri kendi makinende bir kez dene

VM'lerde gerçek oturum olmadığı için abonelik limitleri yalnız senin Mac'inde denenebilir.
UsageAI Bar → Ayarlar → Panel → **Abonelik limitlerini göster**'i aç; Claude ve Codex çubukları
bir dakika içinde gelmeli. Yanlış bir yüzde ya da sıfırlanma saati görürsen ekran görüntüsünü at.

## 3. Apple Developer ID (macOS'ta "Yine de aç" uyarısı kalksın)

Şu an uygulama ad-hoc imzalı; ilk açılışta sağ tık → Aç gerekiyor.

1. <https://developer.apple.com/programs/enroll/> → bireysel üyelik (yıllık 99 USD). Onay birkaç gün sürebilir.
2. Onay gelince Xcode → Settings → Accounts → hesabını ekle → **Manage Certificates → + → Developer ID Application**.
3. Uygulamaya özel parola: <https://account.apple.com> → Oturum Açma ve Güvenlik → Uygulamaya Özel Parolalar.
4. Terminalde bir kez (değerleri sen gir, bana yazma):

   ```bash
   xcrun notarytool store-credentials usageai --apple-id <apple-id> --team-id <TEAM_ID>
   ```

5. Bana "Developer ID hazır, profil adı usageai" de: `release-macos.sh`'ye imza + noter onayı +
   `stapler` adımlarını eklerim, sonraki sürüm uyarısız açılır. Widget (WidgetKit) de bundan sonra
   gelir; uzantı imzası bunu gerektiriyor.

## 4. Windows kod imzası (isteğe bağlı)

İmzasız kurucu SmartScreen'de bir kez "Ek bilgi → Yine de çalıştır" ister; uygulama çalışır.
İmza istersen seçenekler (ikisi de kimlik doğrulaması ister, Türkiye'den uygunluğu başvururken gör):

- **Azure Artifact Signing** (eski adı Trusted Signing): aylık abonelik, bulutta imza. En kolay CI entegrasyonu.
- **Certum açık kaynak kod imzalama sertifikası**: yıllık, açık kaynak geliştiricilere indirimli; kart okuyucu ya da bulut anahtarı.

Birini alınca söyle, `build-windows.sh`'ye imza adımını eklerim.

## 5. Küçük işler

- Chrome'da önceki testlerden kalan Google giriş sekmelerini kapat.
- (İsteğe bağlı) AUR'a yayımlamak istersen AUR hesabı + SSH anahtarı aç; `PKGBUILD` hazır.
