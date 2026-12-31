# Yayın adımları

Hiçbir adım kendiliğinden yükleme yapmaz.

| # | Ne | Nerede | Ön koşul | Başarı ölçütü | Elle mi |
|---|---|---|---|---|---|
| 1 | Mağaza adına karar ver (yapıldı: Tokenjutsu) | — | AR-01 | Ad seçildi | Kutluhan |
| 2 | Adı kodda, metinlerde, sitede ve görsellerde değiştir (yapıldı) | Repo | 1 | Testler geçer | Hayır |
| 3 | Elle test (aşağıda) | Mac | Takım imzalı önizleme | Bütün maddeler geçer | Kutluhan |
| 4 | `scripts/appstore-lite.sh` | Mac, repo kökü | Temiz `main`, yeşil CI | “Ready: … .pkg” | Hayır |
| 5 | App Store Connect kaydı, metinler, görseller, yaş derecesi, gizlilik | App Store Connect | 1 | Ad kabul edilir, “Prepare for Submission” eksiksiz | Hayır, oturum açıksa |
| 6 | Tüccar durumu, sözleşmeler, telefon | App Store Connect | — | Uyarı kalmaz | Kutluhan |
| 7 | `scripts/appstore-lite.sh --upload` | Mac | Kutluhan'ın açık onayı | Derleme listede “Ready” | Onay |
| 8 | TestFlight, en az iki gün | TestFlight | 7 | Çökme yok | Kutluhan |
| 9 | İncelemeye gönder, yayını elle seç | App Store Connect | 8 ve açık onay | “Waiting for Review” | Onay |

Yeni yüklemeden önce `app/project.yml`'de uygulamanın ve widget'ın `CURRENT_PROJECT_VERSION` değerini birlikte artır.

## Elle test

Önizleme: `app/build/LiteNext/Build/Products/Release/Tokenjutsu.app`

1. Aç, tanıtımı bitir, `~/.claude` klasörüne ve `.claude.json` dosyasına izin ver. Yüzde ilerler, sonra tutar görünür.
2. Uygulamadan çık, yeniden aç. İzin yeniden sorulmaz, limitler gelir.
3. Bir saat Claude Code ile çalış. Limitler yenilenir (dosya her yazışta değişir).
4. Bildirimi aç. macOS izin sorar; limit %90 üstündeyse izinden sonra uyarı gelir.
5. Masaüstüne widget ekle, tıkla. Panel açılır.
6. Mac'i uyut, uyandır. Bir dakika içinde sayılar yenilenir.
7. Haftalık kartı kaydet, kopyala, paylaş.
8. Ayarlar açıkken ⌘W, sonra ⌘Q.
9. Wi-Fi kapalıyken aç. Sayılar birkaç saniyede gelir.
10. VoiceOver ile paneli gez.
11. Panelin ••• menüsünden para birimini değiştir; Ayarlar'da dili değiştir, uygulamayı yeniden aç.

## Geri dönüş

Yayından önce: App Store Connect'te derlemeyi çıkar. Yayından sonra: satıştan kaldır, düzeltilmiş sürümü yükle; App Store eski sürüme dönmez.
Kullanıcının kaydı `ledger.gob` ileri sürümle açılırsa silinmez, `.unused` olarak durur.

## İzleme

Uygulama çökme bilgisi göndermez. Çökmeler App Store Connect ve Xcode Organizer'dan (paylaşmayı kabul edenlerden), sorunlar
destek@kutluhangil.dev adresinden izlenir.
