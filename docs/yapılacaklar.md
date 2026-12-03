# Yapılacaklar (Sonraya Kalanlar)

Bu dosya `v0.2.0` sonrası bilerek ertelenen işleri tutar.

## 1. Apple Developer ID, Notarization ve WidgetKit (macOS)

Şu anda macOS uygulaması ve DMG ad-hoc imzalıdır; ilk açılışta sağ tık → Aç (veya `xattr -dr com.apple.quarantine`) gerekir.

- [ ] Apple Developer Program bireysel üyeliği (`developer.apple.com/programs/enroll/`, yıllık 99 USD).
- [ ] Xcode → Settings → Accounts → **Developer ID Application** sertifikasını oluştur.
- [ ] `account.apple.com` üzerinden uygulamaya özel parola oluşturup `notarytool` profilini kaydet:
  ```bash
  xcrun notarytool store-credentials usageai --apple-id <apple-id> --team-id <TEAM_ID>
  ```
- [ ] `scripts/release-macos.sh` içine Developer ID imzalama, `xcrun notarytool submit --wait` ve `xcrun stapler staple` adımlarını ekle.
- [ ] **WidgetKit** masaüstü/bildirim merkezi widget'ı ekle (uzantı imzası Developer ID gerektirir).

## 2. Windows Kod İmzalama (İsteğe Bağlı)

İmzasız kurucu SmartScreen'de ilk çalıştırmada **Ek bilgi → Yine de çalıştır** uyarısı gösterir.

- [ ] Sertifika seçimi:
  - **Azure Artifact Signing** (bulut tabanlı, CI dostu, aylık abonelik), veya
  - **Certum Open Source Code Signing** (açık kaynak indirimli, yıllık).
- [ ] `scripts/build-windows.sh` içine `.exe` ve NSIS kurucu imzalama adımını ekle.

## 3. Diğer Küçük İşler

- [ ] (İsteğe bağlı) `linux/packaging/arch/PKGBUILD` dosyasını AUR'da yayınla.
- [ ] Gerçek makinede Ayarlar → Panel → **Abonelik limitlerini göster** özelliğini Claude/Codex/Antigravity oturumlarıyla doğrula.
