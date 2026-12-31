# Yayına hazırlık raporu

Tokenjutsu 1.0.0 (1), `io.github.kutluhangil.Tokenjutsu` (denetim sırasında adı Burnrate Lite idi). Denetim: 2026-12-31, macOS 27.3, Xcode 27.3 (27C47), Swift 6.4.4, Go 1.27.5.

## Karar: CONDITIONAL GO

Teknik olarak gönderilebilir: bilinen P0 ve P1 yok. Şu ikisi tamamlanmadan gönderilmemeli:

1. **Elle test.** `RELEASE_RUNBOOK.md` adım 3: gerçek klasör izni, bildirim izni, widget, uyku ve yeniden başlatma.
2. **App Store Connect.** Uygulama kaydı (adın boş olduğu burada kesinleşir), yaş derecesi, gizlilik yanıtları, AB tüccar durumu.

Onay Apple'a bağlıdır; bu rapor onayı garanti etmez.

## Ürün

macOS 26+ menü çubuğu uygulaması (SwiftUI + AppKit), WidgetKit eklentisi ve sandbox'ı devralan Go yardımcısı
`tokenjutsu-core`. Hesap, sunucu, satın alma, reklam ve analiz yok.

| Parça | Yer | Görev |
|---|---|---|
| Uygulama | `app/Lite/Sources` | Menü çubuğu, pencereler, bildirim, widget dosyası |
| Arayüz | `app/Packages/UsageKit/Sources/LiteUI` | Panel, dövüş, ayarlar, tanıtım |
| Ortak | `UsageCore`, `DotKit`, `MacVitals` | Çekirdekle konuşma, nokta yazı, CPU ve bellek |
| Çekirdek | `core/cmd/tokenjutsu-core` | Logları okur, fiyatlar, toplamları saklar |
| Widget | `app/Lite/Widget` | Uygulama grubundaki `widget.json`'u gösterir |

Akışlar: tanıtım → klasör izni → ilk okuma → panel. Yan akışlar: ayarlar, limit bildirimi, haftalık kart, widget, örnek veri.

## Puan tablosu

| Alan | Durum | Kanıt | Kalan iş |
|---|---|---|---|
| Security | PASS | `govulncheck` temiz, `gitleaks` 102 commit temiz, imzalı pakette yetkiler denetlendi | Yok |
| Privacy | PASS | `PRIVACY_DATA_INVENTORY.md`; iki sabit adres | App Store Connect yanıtları |
| Performance | PASS | `PERFORMANCE_REPORT.md` | Eski Mac'te ölçüm yok |
| Stability | PARTIAL | Yarış, adres ve iş parçacığı denetçileri temiz; 247 bin bulanık girdi çökmedi | Uyku ve uzun süre testi yeni derlemede yapılmadı |
| Authentication | NOT APPLICABLE | Hesap yok | — |
| Authorization | PASS | Yalnız kullanıcının seçtiği klasörler, salt okunur yer imi | Elle yeniden deneme |
| API | NOT APPLICABLE | Kendi API'si yok; iki açık veri adresi okunur | — |
| Database | PASS | `ledger.gob`: yedek, `fsync`, bozulma testleri | — |
| UI/UX | PARTIAL | Pencere boyu testleri, TR ve EN | Gerçek 13 inç ekran |
| Accessibility | PARTIAL | Etiketler, kontrast ≥ 4,5, Hareketi Azalt, titreme testi | VoiceOver ile elle gezinti |
| App Review | PASS | `APP_STORE_CHECKLIST.md`; AR-01 kapandı | Marka taraması yapılmadı |
| Build | PASS | Release arşivi, evrensel (arm64 + x86_64) | — |
| Signing | PASS | `codesign --verify --deep --strict`; pkg “3rd Party Mac Developer Installer” | — |
| Testing | PARTIAL | `TEST_REPORT.md` | Otomatik arayüz testi yok |
| App Store Connect | NOT VERIFIED | Kayıt oluşturulmadı | `RELEASE_RUNBOOK.md` |
| Release Process | PASS | `scripts/appstore-lite.sh`; CI (REL-03) | — |

## Bulgular

| ID | Önem | Bulgu | Durum |
|---|---|---|---|
| AR-01 | P1 | Mağazada aynı işi yapan bir “Burnrate” var | DÜZELTİLDİ |
| UX-01 | P1 | Ayarlar penceresi 13 inç ekrana sığmıyordu | DÜZELTİLDİ |
| DATA-01 | P1 | Bozuk kayıt dosyası sessizce sıfırlanıyordu | DÜZELTİLDİ |
| STAB-01 | P1 | İlk sayılar ağı bekliyordu | DÜZELTİLDİ |
| LEG-01 | P1 | Açık kaynak lisans metinleri dağıtılmıyordu | DÜZELTİLDİ |
| A11Y-01 | P1 | Patron dövüşü sınırın üstünde yanıp sönüyordu | DÜZELTİLDİ |
| SEC-01 | P2 | Go 1.27.4 standart kütüphanesinde bilinen 4 açık | DÜZELTİLDİ |
| STAB-02 | P2 | Bozuk tarih çekirdeği sonsuz döngüye sokabilirdi | DÜZELTİLDİ |
| STAB-03 | P2 | Bozuk token sayıları toplamları taşırabilirdi | DÜZELTİLDİ |
| STAB-04 | P2 | Fiyat tablosu kilitsiz okunuyordu | DÜZELTİLDİ |
| UX-02 | P2 | İlk limit uyarısı kaybolabiliyordu | DÜZELTİLDİ |
| UX-03 | P2 | ⌘W, ⌘Q, ⌘, çalışmıyordu | DÜZELTİLDİ |
| UX-04 | P2 | Saat dilimi değişince günler kayıyordu | DÜZELTİLDİ |
| META-01 | P2 | Anahtar kelime “ai” kabul edilmez | DÜZELTİLDİ |
| STAB-05 | P3 | İleri tarihli önbellek hiç yenilenmezdi | DÜZELTİLDİ |
| UX-05 | P3 | “Girişte aç” sessizce geri dönüyordu | DÜZELTİLDİ |
| UX-06 | P3 | Bağlantılı `.claude.json` reddediliyordu | DÜZELTİLDİ |
| PERF-01 | P3 | Kapanan pencere bellekte kalıyordu | DÜZELTİLDİ |
| A11Y-02 | P3 | Küçük başlıkların kontrastı 3,9 | DÜZELTİLDİ |
| SEC-02 | P3 | İmza anahtarları `.gitignore`'da yoktu | DÜZELTİLDİ |
| REL-03 | P2 | CI 30 Aralık akşamından beri kırmızıydı | DÜZELTİLDİ |
| TEST-01 | P3 | Bir test bellek denetçisinde düşüyordu | DÜZELTİLDİ |
| REL-01 | P3 | Uyanınca sayılar 60 saniyeye kadar eski kalabilir | AÇIK (kabul) |
| REL-02 | P3 | Klasör izni kodunun test kapsamı %28 | AÇIK (kabul) |

### AR-01 · Mağazada aynı işi yapan bir “Burnrate” var

- **Finding ID:** AR-01
- **Severity:** P1
- **Category:** App Review
- **Status:** DÜZELTİLDİ
- **Description:** “Burnrate: AI Usage & Limits” (Anton Razguliaev, `com.razguliev.tokencounter`) 2026-11-06'dan beri App Store'da, macOS dahil. Menü çubuğunda Claude limitlerini gösteriyor, CLI loglarından token sayıyor. Bizim ad 2026-12-08'de seçildi.
- **Evidence:** iTunes Search/Lookup API, id 6814501061 (2026-12-31); `git log`: “Release 0.5.0: rename to Burnrate”, 2026-12-08
- **File Path:** `docs/lite/store.md`
- **Line Number:** Name
- **Impact:** Guideline 4.1(c) başka geliştiricinin ürün adını izinsiz kullanmayı yasaklar. Ret, sonradan kaldırma ya da marka şikâyeti gelebilir. “Lite” eki onun küçük sürümü izlenimi de verir.
- **Reproduction Steps:** App Store'da “burnrate” ara.
- **Recommended Fix:** Mağaza sürümüne ayrı bir ad seç.
- **Applied Fix:** Kutluhan “Tokenjutsu: AI Limits & Usage” adını seçti; uygulama, paket kimliği, simge, metinler ve site değişti.
- **Verification:** iTunes Search'te ABD ve Türkiye'de “Tokenjutsu” adlı uygulama yok (2026-12-31).
- **Remaining Risk:** Adın boş olduğu ancak App Store Connect kaydı açılınca kesinleşir. Marka taraması yapılmadı.

### UX-01 · Ayarlar penceresi 13 inç ekrana sığmıyordu

- **Finding ID:** UX-01
- **Severity:** P1
- **Category:** UI/UX
- **Status:** DÜZELTİLDİ
- **Description:** Pencerenin doğal yüksekliği 971 punto, yeniden boyutlanmıyor ve kaymıyordu.
- **Evidence:** Pencere ölçümü 460 × 987 (başlık dahil); MacBook Air 13 inç varsayılan yüksekliği 956 punto
- **File Path:** `app/Lite/Sources/AppDelegate.swift`
- **Line Number:** 158
- **Impact:** Alttaki seçenekler ve “Bitti” görünmez, ulaşılamazdı.
- **Reproduction Steps:** 1470 × 956 ekranda Ayarlar'ı aç.
- **Recommended Fix:** Ekrana göre sınırla, sığmazsa kaydır.
- **Applied Fix:** `FittedPage`
- **Verification:** `WindowSizeTests` (600, 860, 2000 punto)
- **Remaining Risk:** Gerçek 13 inç cihazda bakılmadı.

### DATA-01 · Bozuk kayıt dosyası sessizce sıfırlanıyordu

- **Finding ID:** DATA-01
- **Severity:** P1
- **Category:** Veri bütünlüğü
- **Status:** DÜZELTİLDİ
- **Description:** `ledger.gob` okunamayınca boş kayıtla başlanıyor, sonraki kayıt eskisinin üstüne yazıyordu. Diske yazma da `fsync` ile kesinleşmiyordu.
- **Evidence:** Kod okuma ve test
- **File Path:** `core/internal/ledger/ledger.go`
- **Line Number:** 113, 230
- **Impact:** Logları silinmiş eski günlerin toplamı geri gelmemek üzere kaybolurdu.
- **Reproduction Steps:** Dosyayı ortadan kes, uygulamayı aç.
- **Recommended Fix:** Yedek tut, bozuk dosyayı kenara al, `fsync`.
- **Applied Fix:** `.bak` yedeği, `.unused` olarak kenara alma, `Sync`
- **Verification:** `TestADamagedLedgerFallsBackToTheOneBefore`, `TestAnUnusableLedgerIsSetAside`, `TestAFailedSaveKeepsTheLedger`
- **Remaining Risk:** Yedek aynı diskte; disk arızasını karşılamaz.

### STAB-01 · İlk sayılar ağı bekliyordu

- **Finding ID:** STAB-01
- **Severity:** P1
- **Category:** Çevrimdışı
- **Status:** DÜZELTİLDİ
- **Description:** Fiyat ve kur indirmesi ilk okumadan önce, sırayla yapılıyordu. Başarısız indirme 6 saat sonra deneniyordu.
- **Evidence:** Eskimiş önbellek ve yanıt vermeyen vekil sunucuyla ölçüm: 37,8–40,4 s
- **File Path:** `core/internal/engine/engine.go`
- **Line Number:** 86
- **Impact:** Otel ya da uçak ağında uygulama 40 saniyeye kadar boş görünürdü.
- **Reproduction Steps:** `HTTPS_PROXY`'yi yanıt vermeyen bir porta ver, çekirdeği başlat.
- **Recommended Fix:** İndirmeyi arka plana al.
- **Applied Fix:** `Open` yalnız diskten okur; `Refresh` yanda çalışır, hata sonrası 10 dakikada bir dener
- **Verification:** `TestASilentNetworkHoldsNothingUp`; aynı koşulda ölçüm 0,4–0,9 s
- **Remaining Risk:** Yok

### LEG-01 · Açık kaynak lisans metinleri dağıtılmıyordu

- **Finding ID:** LEG-01
- **Severity:** P1
- **Category:** Lisans
- **Status:** DÜZELTİLDİ
- **Description:** Çekirdeğe giren Go modülleri BSD ve MIT lisanslı; metinlerinin ikili dosyayla gitmesi şart. Hiçbir pakette yoktu.
- **Evidence:** `go list -deps` ve lisans dosyaları; paketin dosya listesi
- **File Path:** `scripts/licenses.py`
- **Line Number:** 1
- **Impact:** Lisans ihlali (guideline 5.2).
- **Reproduction Steps:** Paketin içinde lisans ara.
- **Recommended Fix:** Metinleri topla, her pakete koy.
- **Applied Fix:** `licenses/core.txt`, `licenses/windows.txt`; Ayarlar › Hakkında; Linux ve Windows paketleri
- **Verification:** Mağaza betiği dosyayı arar; CI `licenses.py --check`
- **Remaining Risk:** Linux ve Windows paketleri yeniden derlenmedi, sonraki sürümde girer.

### A11Y-01 · Patron dövüşü sınırın üstünde yanıp sönüyordu

- **Finding ID:** A11Y-01
- **Severity:** P1
- **Category:** Erişilebilirlik
- **Status:** DÜZELTİLDİ
- **Description:** Patron her vuruşta parlıyordu; gövdesi sahnenin dörtte biri.
- **Evidence:** Kare kare parlaklık ölçümü: noktaların %27'si saniyede üçten çok parladı (WCAG 2.3.1 sınırı %25)
- **File Path:** `app/Packages/UsageKit/Sources/LiteUI/FightBoss.swift`
- **Line Number:** 21
- **Impact:** Işığa duyarlı epilepside nöbet riski.
- **Reproduction Steps:** Patron saldırısını izle.
- **Recommended Fix:** Parlamayı seyrelt.
- **Applied Fix:** En çok 0,45 saniyede bir parlar
- **Verification:** `FlickerTests`; en kötü değer %23, abartılı yükte
- **Remaining Risk:** Sınıra yakın. Hareketi Azalt açıkken sahne durur.

### SEC-01 · Go 1.27.4 standart kütüphanesinde bilinen 4 açık

- **Finding ID:** SEC-01
- **Severity:** P2
- **Category:** Tedarik zinciri
- **Status:** DÜZELTİLDİ
- **Description:** GO-2026-7052, 7051, 7049, 7038.
- **Evidence:** `govulncheck` çıktısı
- **File Path:** `core/go.mod`
- **Line Number:** 5
- **Impact:** İndirme sırasında bellek ya da CPU tüketimi; yalnız iki sabit adrese bağlanıldığı için düşük olasılık.
- **Reproduction Steps:** `govulncheck ./...`
- **Recommended Fix:** Go 1.27.5
- **Applied Fix:** `toolchain go1.27.5`; mağaza betiği her derlemede tarar
- **Verification:** “No vulnerabilities found.”
- **Remaining Risk:** Yeni açıklar için CI taraması sürer.

### STAB-02 · Bozuk tarih çekirdeği sonsuz döngüye sokabilirdi

- **Finding ID:** STAB-02
- **Severity:** P2
- **Category:** Kararlılık
- **Status:** DÜZELTİLDİ
- **Description:** Yılı 9999'u aşan bir sıfırlanma zamanı JSON'a yazılamıyor, izleme bitiyor, çekirdek iki saniyede bir yeniden açılıyordu.
- **Evidence:** Kod okuma, test
- **File Path:** `core/internal/limits/limits.go`
- **Line Number:** 159
- **Impact:** Uygulama kullanılamaz, CPU harcanır.
- **Reproduction Steps:** `resets_at` değeri çok büyük bir log satırı.
- **Recommended Fix:** Aralık denetimi.
- **Applied Fix:** Aralık denetimi; yazılamayan olay atlanır; yeniden açma gecikmesi büyür (`CoreClient.swift:114`)
- **Verification:** `TestDamagedDatesAndLengthsAreNoLimits`, `TestAnEventThatIsNoJSONDoesNotEndTheWatch`, `aCoreThatKeepsDyingIsStartedLessAndLess`, `FuzzReadings`
- **Remaining Risk:** Yok

### STAB-03 · Bozuk token sayıları toplamları taşırabilirdi

- **Finding ID:** STAB-03
- **Severity:** P2
- **Category:** Kararlılık
- **Status:** DÜZELTİLDİ
- **Description:** Negatif ya da çok büyük sayı süzülmüyordu.
- **Evidence:** Kod okuma, test
- **File Path:** `core/internal/ledger/ledger.go`
- **Line Number:** 257
- **Impact:** Yanlış ya da eksi toplam, kalıcı olarak.
- **Reproduction Steps:** `input_tokens` = 9223372036854775807.
- **Recommended Fix:** Makul olmayan kaydı atla.
- **Applied Fix:** `Usage.Plausible` (10¹² sınırı)
- **Verification:** `TestImpossibleCountsAreLeftOut`
- **Remaining Risk:** Daha önce böyle bir kayıt işlendiyse kalır.

### STAB-04 · Fiyat tablosu kilitsiz okunuyordu

- **Finding ID:** STAB-04
- **Severity:** P2
- **Category:** Eşzamanlılık
- **Status:** DÜZELTİLDİ
- **Description:** Yenileme sırasında yazılan alan izleme döngüsünde kilitsiz okunuyordu.
- **Evidence:** Kod okuma
- **File Path:** `core/internal/engine/engine.go`
- **Line Number:** 111
- **Impact:** Nadir, belirsiz davranış.
- **Reproduction Steps:** Yenileme anında çalışan oturum.
- **Recommended Fix:** Kilit altında oku.
- **Applied Fix:** `outputPrice`
- **Verification:** `go test -race`
- **Remaining Risk:** Yok

### UX-02 · İlk limit uyarısı kaybolabiliyordu

- **Finding ID:** UX-02
- **Severity:** P2
- **Category:** Bildirim
- **Status:** DÜZELTİLDİ
- **Description:** Uyarı, sistem izin sorusu yanıtlanmadan “verildi” sayılıyordu.
- **Evidence:** Kod okuma
- **File Path:** `app/Lite/Sources/LimitNotifier.swift`
- **Line Number:** 40
- **Impact:** Kullanıcı o pencere için hiç uyarı almazdı.
- **Reproduction Steps:** Limit %90 üstündeyken seçeneği aç.
- **Recommended Fix:** İzin gelene kadar bekle.
- **Applied Fix:** `isAllowed`
- **Verification:** Derleme ve kod okuma
- **Remaining Risk:** Gerçek izin penceresi elle denenmeli.

### UX-03 · ⌘W, ⌘Q, ⌘, çalışmıyordu

- **Finding ID:** UX-03
- **Severity:** P2
- **Category:** macOS
- **Status:** DÜZELTİLDİ
- **Description:** Dock simgesiz uygulamanın ana menüsü yoktu.
- **Evidence:** Kod okuma; yalıtılmış kopyada menü denemesi
- **File Path:** `app/Lite/Sources/MainMenu.swift`
- **Line Number:** 1
- **Impact:** Pencereler klavyeyle kapanmazdı.
- **Reproduction Steps:** Ayarlar açıkken ⌘W.
- **Recommended Fix:** Ana menü ekle.
- **Applied Fix:** `MainMenu`
- **Verification:** Yalıtılmış kopyada “Close” pencereyi kapattı
- **Remaining Risk:** Tuşların kendisi basılarak denenmedi.

### UX-04 · Saat dilimi değişince günler kayıyordu

- **Finding ID:** UX-04
- **Severity:** P2
- **Category:** Zaman
- **Status:** DÜZELTİLDİ
- **Description:** Çekirdek dilimi yalnız açılışta okur.
- **Evidence:** Kod okuma
- **File Path:** `app/Lite/Sources/AppDelegate.swift`
- **Line Number:** 103
- **Impact:** Seyahatte “bugün” yanlış güne yazılırdı.
- **Reproduction Steps:** Uygulama açıkken dilimi değiştir.
- **Recommended Fix:** Çekirdeği yeniden başlat.
- **Applied Fix:** `timeZoneChanged`
- **Verification:** Derleme ve kod okuma
- **Remaining Risk:** Elle denenmeli.

### META-01 · Anahtar kelime “ai” kabul edilmez

- **Finding ID:** META-01
- **Severity:** P2
- **Category:** Mağaza metni
- **Status:** DÜZELTİLDİ
- **Description:** Apple her anahtar kelimenin ikiden çok karakter olmasını ister.
- **Evidence:** App Store Connect yardımı, 2026-12-31
- **File Path:** `docs/lite/store.md`
- **Line Number:** Keywords
- **Impact:** App Store Connect alanı reddeder.
- **Reproduction Steps:** —
- **Recommended Fix:** Kaldır.
- **Applied Fix:** “ai” ve “awake” çıktı, “limits” girdi
- **Verification:** Bayt sayımı: sınır içinde
- **Remaining Risk:** Yok

### STAB-05 · İleri tarihli önbellek hiç yenilenmezdi

- **Finding ID:** STAB-05
- **Severity:** P3
- **Category:** Ağ
- **Status:** DÜZELTİLDİ
- **Description:** Saat bir kez ileri alınmışsa dosya hep “taze” sayılıyordu.
- **Evidence:** Kod okuma
- **File Path:** `core/internal/pricing/refresh.go`
- **Line Number:** 77
- **Impact:** Eski fiyatlar.
- **Reproduction Steps:** Saati ileri al, indir, geri al.
- **Recommended Fix:** Yaşı iki yönlü denetle.
- **Applied Fix:** `isFresh`
- **Verification:** `TestACacheFromTheFutureIsNotFresh`
- **Remaining Risk:** Yok

### UX-05 · “Girişte aç” sessizce geri dönüyordu

- **Finding ID:** UX-05
- **Severity:** P3
- **Category:** macOS
- **Status:** DÜZELTİLDİ
- **Description:** macOS onay beklerken nedeni söylenmiyordu.
- **Evidence:** Kod okuma
- **File Path:** `app/Packages/UsageKit/Sources/LiteUI/LiteSettings.swift`
- **Line Number:** 201
- **Impact:** Seçenek bozuk sanılırdı.
- **Reproduction Steps:** Oturum Açma Öğeleri'nden kapat, sonra aç.
- **Recommended Fix:** Durumu göster.
- **Applied Fix:** Açıklama ve ilgili sistem ayarı
- **Verification:** Derleme
- **Remaining Risk:** Elle denenmeli.

### UX-06 · Bağlantılı `.claude.json` reddediliyordu

- **Finding ID:** UX-06
- **Severity:** P3
- **Category:** Dosya izni
- **Status:** DÜZELTİLDİ
- **Description:** Seçim penceresi bağlantıyı izler, gerçek dosyanın adı farklı olabilir.
- **Evidence:** Kod okuma, test
- **File Path:** `app/Packages/UsageKit/Sources/LiteUI/LiteTools.swift`
- **Line Number:** 73
- **Impact:** Dotfiles kullananlar limit göremezdi.
- **Reproduction Steps:** Dosyayı bağlantı yap, izin ver.
- **Recommended Fix:** İçeriğe bak.
- **Applied Fix:** `cachedUsageUtilization` alanı aranır
- **Verification:** `LiteBoardTests`
- **Remaining Risk:** Yok

### PERF-01 · Kapanan pencere bellekte kalıyordu

- **Finding ID:** PERF-01
- **Severity:** P3
- **Category:** Bellek
- **Status:** DÜZELTİLDİ
- **Description:** İçeriği ve animasyonu yaşamaya devam ediyordu.
- **Evidence:** `heap`: kapandıktan sonra 1 `NSHostingController`
- **File Path:** `app/Lite/Sources/AppDelegate.swift`
- **Line Number:** 179
- **Impact:** Gereksiz bellek ve CPU.
- **Reproduction Steps:** Ayarlar'ı aç, kapat.
- **Recommended Fix:** Pencereyi bırak.
- **Applied Fix:** `windowWillClose`
- **Verification:** `heap`: 0, `leaks`: 0
- **Remaining Risk:** Yok

### A11Y-02 · Küçük başlıkların kontrastı 3,9

- **Finding ID:** A11Y-02
- **Severity:** P3
- **Category:** Kontrast
- **Status:** DÜZELTİLDİ
- **Description:** AA sınırı 4,5.
- **Evidence:** Hesap
- **File Path:** `app/Packages/UsageKit/Sources/LiteUI/LiteTheme.swift`
- **Line Number:** 8
- **Impact:** Az görenler için okunması zor.
- **Reproduction Steps:** —
- **Recommended Fix:** Rengi aç.
- **Applied Fix:** 0,54 → 0,60 gri; 4,7
- **Verification:** Hesap
- **Remaining Risk:** `warn` rengi levhanın en üst kenarında 4,2; kullanıldığı koyu zeminde 5,5.

### SEC-02 · İmza anahtarları `.gitignore`'da yoktu

- **Finding ID:** SEC-02
- **Severity:** P3
- **Category:** Sır yönetimi
- **Status:** DÜZELTİLDİ
- **Description:** Geçmişte anahtar yok, ama yanlışlıkla eklenebilirdi.
- **Evidence:** `gitleaks`: sızıntı yok
- **File Path:** `.gitignore`
- **Line Number:** 5
- **Impact:** Kaza riski.
- **Reproduction Steps:** —
- **Recommended Fix:** Desen ekle.
- **Applied Fix:** `*.p8 *.p12 *.cer *.mobileprovision *.provisionprofile`
- **Verification:** `git diff`
- **Remaining Risk:** Yok

### REL-03 · CI 30 Aralık akşamından beri kırmızıydı

- **Finding ID:** REL-03
- **Severity:** P2
- **Category:** CI/CD
- **Status:** DÜZELTİLDİ
- **Description:** CI makinesindeki Xcode 26.6'da `swift test` metin kataloglarını derlemiyor; iki Türkçe testi `tr.lproj` bulamıyordu. Üründe metinler var.
- **Evidence:** `gh run list`: 8 başarısız çalışma; arşivde üç `tr.lproj`
- **File Path:** `.github/workflows/ci.yml`
- **Line Number:** 81
- **Impact:** Gerçek bir gerileme fark edilmezdi; paket yapılandırması CI'da hiç derlenmiyordu, çünkü test adımı önce düşüyordu.
- **Reproduction Steps:** Herhangi bir commit'in CI sonucuna bak.
- **Recommended Fix:** Testleri `xcodebuild test` ile çalıştır.
- **Applied Fix:** CI adımı değişti
- **Verification:** Yerelde aynı komut: 132 test geçti; CI çalışması 52925246877: beş iş de başarılı
- **Remaining Risk:** Yok

### TEST-01 · Bir test bellek denetçisinde düşüyordu

- **Finding ID:** TEST-01
- **Severity:** P3
- **Category:** Test
- **Status:** DÜZELTİLDİ
- **Description:** İsteğe bağlı `UInt64` düz sayıyla karşılaştırılınca `#expect` açılımı 8 baytlık yerden 9 bayt okuyor. Uygulama kodu yığında yok; modül yalnız tam sürümde.
- **Evidence:** Address Sanitizer: stack-buffer-overflow
- **File Path:** `app/Packages/UsageKit/Tests/UsageToolsTests/DockerTests.swift`
- **Line Number:** 31
- **Impact:** Uygulamaya etkisi yok; denetçi çalışması yarıda kesiliyordu.
- **Reproduction Steps:** `swift test --sanitize=address --filter UsageToolsTests`
- **Recommended Fix:** Değeri önce çöz.
- **Applied Fix:** `#require`
- **Verification:** Address Sanitizer: 132 test, 0 hata
- **Remaining Risk:** Yok

### REL-01 · Uyanınca sayılar 60 saniyeye kadar eski kalabilir

- **Finding ID:** REL-01
- **Severity:** P3
- **Category:** Bakım
- **Status:** AÇIK (kabul)
- **Description:** İzleme saati uyku sırasında durur.
- **Evidence:** Kod okuma
- **File Path:** `core/internal/engine/watch.go`
- **Line Number:** 26
- **Impact:** Kısa süreli eski veri.
- **Reproduction Steps:** Mac'i uyut, uyandır.
- **Recommended Fix:** İleride uyanma bildirimi.
- **Applied Fix:** Yok
- **Verification:** —
- **Remaining Risk:** Kendiliğinden düzelir.

### REL-02 · Klasör izni kodunun test kapsamı %28

- **Finding ID:** REL-02
- **Severity:** P3
- **Category:** Test
- **Status:** AÇIK (kabul)
- **Description:** Seçim penceresi ve kalıcı izin birim testinde açılamaz.
- **Evidence:** `swift test --enable-code-coverage`
- **File Path:** `app/Packages/UsageKit/Sources/LiteUI/FolderAccess.swift`
- **Line Number:** 1
- **Impact:** Gerileme geç fark edilir.
- **Reproduction Steps:** —
- **Recommended Fix:** Her sürümde elle senaryo.
- **Applied Fix:** `RELEASE_RUNBOOK.md` adımı
- **Verification:** —
- **Remaining Risk:** Elle test gerekir.

## Kapsam dışı ya da doğrulanmayan

- **NOT APPLICABLE:** giriş, satın alma, uzak bildirim, ATT, WebView, hesap silme, kamera, konum, arka uç veritabanı.
- **NOT VERIFIED:** Intel Mac, 13 inç ekran, VoiceOver ile tam gezinti, gerçek bildirim ve widget yenilenmesi, macOS 26.0 (denetim 27.3'te yapıldı).
- `~/Library/Logs/DiagnosticReports`'taki 9 çekirdek raporu uygulama hatası değil: sekizi çalışan ikilinin üstüne derleme yazıldığı için
  (`Code Signature Invalid`), biri yardımcı terminalden sandbox'sız başlatıldığı için.
