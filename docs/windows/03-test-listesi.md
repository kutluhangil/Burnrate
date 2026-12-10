# 03 · Test listesi

Her maddeyi dene, sonucu [rapor-sablonu.md](rapor-sablonu.md)'ye **geçti / kaldı / atlandı**
olarak yaz. "Kaldı" ise ne gördüğünü ve ekran görüntüsünü ekle.

Hazırlık: uygulama [02-kurulum.md](02-kurulum.md)'deki deneme kayıtlarıyla açık olsun (gerçek
araç kullanıyorsan onlarla). Ekran görüntüleri `%USERPROFILE%\burnrate-test\` klasörüne.
Görsel maddelerde (simge, animasyon, renk) ajan Kutluhan'a ne yapacağını söyler ve gördüğünü sorar.

## A. Tepsi ve açılış

| # | Adım | Beklenen |
|---|---|---|
| A1 | Görev çubuğunun sağ ucuna, saatin soluna bak; yoksa `^` okuna tıkla | Claude karakteri. Görev çubuğunda Burnrate düğmesi **yok** (doğru davranış) |
| A2 | Fareyi simgenin üstünde tut | İpucu: `Burnrate` ve altında `Bugün ~$12,40 · 34M token` gibi bir satır |
| A3 | Simgeye sol tıkla (ilk açılışta) | Ayarlar penceresinde 4 adımlı karşılama: Hoş geldin · Araçlar · Limitler · Birkaç seçim; **Bitti** ile kapanır |
| A4 | Simgeye yeniden sol tıkla | Panel simgenin üstünde açılır: kum zemin, renk lekeleri, siyah cam karolar; karolar sırayla yükselir |
| A5 | Panelin dışına tıkla | Panel kapanır |
| A6 | Simgeye sağ tıkla | Menü: durum satırı (soluk), Burnrate'i Aç, Ayarlar…, Yenile, Çık |
| A7 | Ekran görüntüsü: `a-panel.png`, `a-menu.png` | |

## B. Panel (DotTiles)

| # | Adım | Beklenen |
|---|---|---|
| B1 | Panelin üstü | Solda "Burnrate" ve tarih (bir araç çalışıyorsa proje · araç), ortada küçük siyah terminal kendi rakamlarını yazar, sağda **Boşta / Çalışıyor** hapı |
| B2 | Sekmeler | **Genel** ve kayıtları bulunan her araç için logolu sekme; seçili sekme siyah hap olur ve adını gösterir |
| B3 | Bugün · Hafta · Ay · Yıl · Tümü arasında geç | Seçim hapı kayar; nokta matris tutar sayarak yeni değere gider |
| B4 | Limitler satırı | Her araç için bir karo (5 sa, 7 g, çubuk, yüzde; %90 üstü kırmızı). Claude ölçümü yoksa "Durum satırına Ayarlar'dan izin ver" |
| B5 | Bir limit karosuna tıkla | O aracın sekmesi: tek cümle, pencereler, sıfırlanma, hız, Bugün / Bu pencere / 30 gün, son 30 gün, son oturumlar |
| B6 | Fareyi Harcama grafiğinde bir sütunun üstünde gezdir | Sütunun üstünde tarih, tutar ve token |
| B7 | Alt satırdaki ↻ (Yenile) ya da `Ctrl+R` | Simge bir tur döner; birkaç saniye içinde "Güncellendi" saati yenilenir |
| B8 | Alt satırdaki ⋯ → **CSV dışa aktar…** | Kaydet penceresi; dosya `date,tool,cost_usd,tokens,active_minutes` ile başlar |
| B9 | ⋯ → **JSON dışa aktar…** | Kaydedilen dosya `{"type":"snapshot"` ile başlar |
| B10 | Panel açıkken `Esc` | Panel kapanır |

## C. Ayarlar (paneldeki ⚙, tepsi menüsündeki **Ayarlar…** ya da `Ctrl+,`)

| # | Adım | Beklenen |
|---|---|---|
| C1 | Ayarlar açılınca | Sekmeler: Genel · Panel · Düzen · Limitler · Para · Araçlar · Tepsi; kum zemin üstünde cam satırlar |
| C2 | Genel → Dil → **Türkçe**, sonra **English**, sonra **Türkçe** | Metinler anında değişir; tepsi menüsü ve ipucu da |
| C3 | Düzen → Harcama satırını sürükleyip en üste bırak (ya da `Alt+↑`) | Panelde Harcama karosu en üste çıkar |
| C4 | Düzen → Gizli rafındaki Docker'da **+** | Docker Desktop çalışıyorsa panelde Docker karosu (proje başına çalışan/toplam); kurulu değilse karo çıkmaz |
| C5 | Düzen → **Varsayılan düzen** | Sıra ve gizli karolar ilk hâline döner |
| C6 | Panel → "30 günlük dönem" aç | Dönem seçicide **30g** |
| C7 | Para → **TRY** | Birkaç saniye içinde tutarlar `₺` ile ("Kur" satırında `1 USD = … TRY · tarih`) |
| C8 | Para → "Kurları her gün indir" kapat, Kur'a `40` yaz | Tutarlar 40 ile çarpılmış; satır "Elle girildi" der |
| C9 | Para → Günlük sınır: bugünkü tutarın biraz altı | Maliyet karosu kırmızı, altta "bütçenin %1xx"; sağ altta bir Windows bildirimi ("Bugünün bütçesi doldu") |
| C10 | Uygulamayı Çık ile kapatıp yeniden aç | Aynı gün için bildirim **tekrar gelmez** |
| C11 | Araçlar → Codex'i kapat | Codex sekmesi ve satırları kalkar, Araçlar'da "Kapalı" yazar |
| C12 | Tepsi → "Karakteri göster" kapat / aç | Tepsi simgesi sabitlenir / geri gelir |
| C13 | Panel → İpucunda görünen → Bu haftaki tutar | Tepsi ipucu haftalık tutarı gösterir |
| C14 | Genel → "Girişte başlat" aç | `reg query HKCU\Software\Microsoft\Windows\CurrentVersion\Run /v "Burnrate"` bir satır döndürür |
| C15 | Genel → Güncellemeler → **Güncellemeleri denetle** | "En güncel sürümü kullanıyorsun." (ya da yeni sürüm varsa İndir) |
| C16 | Ekran görüntüsü: `c-ayarlar-genel.png`, `c-ayarlar-duzen.png` | |

## D. Limitler (gizlilik testi, giriş yapmadan)

| # | Adım | Beklenen |
|---|---|---|
| D1 | Ayarlar → Limitler → "Ağ üzerinden canlı kota" aç | Limit karoları "Henüz ölçüm yok" der (bu VM'de Claude/Codex/Antigravity oturumu yok) |
| D2 | 1 dakika bekle | **Hiçbir tarayıcı penceresi ya da giriş sayfası açılmamış olmalı** |
| D3 | `& "$env:LOCALAPPDATA\Programs\Burnrate\burnrate-core.exe" quota` | Her sağlayıcı için `"state": "missing"` |
| D4 | Limitler → Claude planı **Pro** | Claude karosunda "tahmin" işaretli pencereler; tahminler bildirim **göndermez** |
| D5 | Limitler → Claude: durum satırı → **İzin ver**, sonra **Geri al** | `%USERPROFILE%\.claude\settings.json` yedeklenip `statusLine` eklenir; Geri al dosyayı bayt bayt geri getirir (`fc /b` ile yedeğe karşı) |

Bir tarayıcı açıldıysa ya da giriş penceresi çıktıysa bu ciddi bir hatadır: raporda en üste yaz.

## E. Görünüm ve sistem

| # | Adım | Beklenen |
|---|---|---|
| E1 | Ayarlar (Windows) → Kişiselleştirme → Renkler → **Açık** mod | Tepsi simgesi görünür kalır; panel yine kum zemin ve siyah cam karolar |
| E2 | Ayarlar (Windows) → Erişilebilirlik → Görsel efektler → **Animasyon efektleri kapalı** | Panel animasyonsuz, hemen açılır |
| E3 | Ekran ölçeğini %150 yap (Ayarlar → Sistem → Ekran) | Panel ve simge bulanık değil, keskin |
| E4 | Görev Yöneticisi → Ayrıntılar | `Burnrate.exe` ve `burnrate-core.exe` var; ikincisinin konsol penceresi **yok** |
| E5 | Tepsi → Çık | İkisi de kapanır (Görev Yöneticisi'nde kalmaz) |
| E6 | Uygulamayı iki kez başlat | İkinci açılış yeni simge eklemez, yalnız paneli açar |
| E7 | Kaldır (02'deki "Kaldırma") | Başlat menüsü kısayolu ve Yüklü uygulamalar girdisi gider |

## G. Gerçek kayıt (ajan Gemini CLI ya da Antigravity ise)

| # | Adım | Beklenen |
|---|---|---|
| G1 | Uygulamayı deneme değişkenleri **olmadan** aç (Çık, sonra Başlat → Burnrate) | Araçlar kartında ajanın kendi oturumu görünür (Gemini CLI ya da Antigravity satırı, sıfırdan büyük token) |
| G2 | Ajan çalışırken tepsi simgesine bak | Claude karakteri çalışır, durunca uyur; panel başlığındaki hap **Çalışıyor** olur |
| G3 | Ajan çalışırken paneli aç | Panel çalışan aracın sekmesinde açılır (Panel → "Çalışan araçla aç" açıksa) |
