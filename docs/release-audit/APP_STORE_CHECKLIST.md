# App Store kontrol listesi

Apple belgeleri 2026-12-31'de okundu: App Review Guidelines (son güncelleme 16 Ekim 2026), Upcoming Requirements, App Store Connect yardımı.

## Zorunlu

- [x] Sandbox, tek paket, yalnız gereken yetkiler (2.4.5(i), (ii))
- [x] Girişte açılma yalnız izinle; çıkınca süreç kalmaz (2.4.5(iii))
- [x] Dışarıdan kod inmez, kendini güncellemez, lisans ekranı yok (2.4.5(iv)–(vii))
- [x] Yalnız açık API (2.5.1); mağaza betiği ikilide arar
- [x] Güncel Xcode ve SDK (27.3)
- [x] Karantina işareti yok; betik denetler
- [x] Gizlilik sayfası, uygulama içi bağlantı (5.1.1)
- [x] Hesap yok; inceleyici için örnek veri (2.1)
- [x] Araç logoları ve maskotları yok; adlar yalnız log biçimini anlatır (5.2)
- [x] Açık kaynak lisans metinleri pakette
- [x] Metinler sınır içinde; anahtar kelimeler ikiden uzun
- [x] Beş ekran görüntüsü, 2880 × 1800, gerçek panel (2.3.3)
- [x] `ITSAppUsesNonExemptEncryption` = false
- [x] Kendine özgü ad: Tokenjutsu (4.1(c)), AR-01
- [ ] App Store Connect kaydı ve paket yüklemesi
- [ ] Yaş derecesi soruları: çizgi film şiddeti “Frequent”, beklenen sonuç 13+
- [ ] Uygulama gizliliği: Data Not Collected
- [ ] AB için tüccar durumu beyanı (DSA)
- [ ] Elle test (`RELEASE_RUNBOOK.md` adım 3)

## Önerilen

- [x] Hareketi Azalt, kontrast, titreme sınırı
- [x] Uygulama Türkçe ve İngilizce, mağaza sayfası İngilizce
- [ ] VoiceOver ile tam gezinti
- [ ] TestFlight ile birkaç gün deneme
