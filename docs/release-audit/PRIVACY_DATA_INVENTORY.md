# Gizlilik ve veri envanteri

Denetim: 2026-12-31. Geliştirici hiçbir veri almaz; App Store Connect yanıtı “Data Not Collected”.

| Veri | Kaynak | Nerede kalır | Dışarı çıkar mı | Silme |
|---|---|---|---|---|
| Token sayısı, model, saat | Araç logları | `ledger.gob`, sandbox kabı | Hayır | Kap silinince |
| Oturum kimliği, proje klasörü adı, dal adı | Araç logları | `ledger.gob` | Hayır | Kap silinince |
| Limit yüzdesi, sıfırlanma, ölçüm zamanı | Loglar, `~/.claude.json` | Bellek; 90 % uyarısının anahtarı `UserDefaults`'ta | Hayır | Kap silinince |
| İstem ve yanıt metni | Aynı log dosyaları | Saklanmaz, çözülmez | Hayır | — |
| Klasör izinleri | Kullanıcının seçimi | Yer imi, `UserDefaults` | Hayır | Ayarlar › Kapat |
| Ayarlar, seviyeler, rozetler | Uygulama | `UserDefaults` | Hayır | Kap silinince |
| Widget özeti | Uygulama | Uygulama grubu, `widget.json` | Hayır | Grup klasörü silinince |
| IP adresi | Her indirme | `models.dev`, `frankfurter.dev` görür | Evet, kaçınılmaz | Ayarlar'dan indirme kapatılır |

İstekler kullanıcı ya da kullanım bilgisi taşımaz; `User-Agent` yalnız program adıdır.

| Konu | Sonuç |
|---|---|
| Gizlilik sayfası | PASS: iki dilde canlı (HTTP 200), metin davranışla karşılaştırıldı |
| Uygulama içinden bağlantı | PASS: Ayarlar'ın altı |
| `PrivacyInfo.xcprivacy` | PASS: uygulama ve widget'ta; UserDefaults CA92.1, dosya zamanı 3B52.1. Apple'ın belgesi bu şartı iOS, iPadOS, tvOS, visionOS ve watchOS için sayar; macOS'ta ek olarak duruyor |
| ATT, konum, kamera, kişiler | NOT APPLICABLE |
| Hesap silme (5.1.1(v)) | NOT APPLICABLE: hesap yok |
| Bildirim izni | PASS: yalnız kullanıcı seçeneği açınca sorulur |
