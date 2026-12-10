# 04 · Test listesi

Her maddeyi dene, sonucu [rapor-sablonu.md](rapor-sablonu.md)'ye **geçti / kaldı / atlandı**
olarak yaz. "Kaldı" ise ne gördüğünü, hata çıktısını ve ekran görüntüsünü ekle.

Hazırlık: uygulama [02-kurulum.md](02-kurulum.md)'deki deneme kayıtlarıyla açık olsun
(gerçek araç kullanıyorsan onlarla). Ekran görüntüsü: `PrtSc` (Kutluhan alır).
Görsel maddelerde (simge, animasyon, renk) ajan Kutluhan'a ne yapacağını söyler ve gördüğünü sorar.
Hepsini `~/burnrate-test/` klasörüne kaydet.

## A. Açılış ve tepsi

| # | Adım | Beklenen |
|---|---|---|
| A1 | Uygulamalar menüsünden **Burnrate**'ı aç | İlk açılışta 4 adımlı karşılama (Hoş geldin · Araçlar · Limitler · Birkaç seçim); **Bitti** deyince kum zeminli pencere açılır, karolar alttan sırayla yükselir |
| A2 | Üst çubuğun sağına bak (saatin, ses/ağ simgelerinin yanı) | Claude karakteri ve yanında bugünün tutarı (ör. `$12.40`) |
| A3 | Simgeye sol tıkla | Pencere açılır/kapanır |
| A4 | Simgeye sağ tıkla | Menü: durum satırı, Aç, Tercihler, Çık |
| A5 | Pencereyi kapat (X) | Uygulama tepside kalır (Ayarlar › Genel'de "Tepside çalışmaya devam et" açıksa) |
| A6 | Ekran görüntüsü: `a-pencere.png`, `a-tepsi.png` | |

## B. Pencere (DotTiles)

| # | Adım | Beklenen |
|---|---|---|
| B1 | Pencerenin üstü | Solda "Burnrate" ve tarih (bir araç çalışıyorsa proje · araç), ortada iki satırlık küçük siyah terminal kendi rakamlarını yazar, sağda **Boşta / Çalışıyor** hapı |
| B2 | Sekmeler | **Genel** ve kayıtları bulunan her araç için logolu sekme; seçili sekme siyah hap olur ve adını gösterir |
| B3 | Bugün · Hafta · Ay · Yıl · Tümü arasında geç | Nokta matris tutar sayarak değişir; karolar yeniden yükselir |
| B4 | Limitler satırı | Her araç için bir karo: pencere kısaltması (5 sa, 7 g), çubuk ve yüzde; %90 üstü kırmızı. Claude ölçümü yoksa "Durum satırına Ayarlar'dan izin ver" |
| B5 | Bir limit karosuna tıkla | O aracın sekmesi açılır: tek cümle ("%40 kaldı · bol yer var" gibi), pencereler, sıfırlanma saati, hız satırı, Bugün / Bu pencere / 30 gün, son 30 gün grafiği, son oturumlar |
| B6 | Harcama grafiğinde bir sütunun üstünde bekle | İpucunda tarih, tutar ve token |
| B7 | Alt bilgide ⟳ ya da `Ctrl+R` | Hata vermez, veriler yeniden okunur |
| B8 | Alt bilgide ⋮ → **CSV dışa aktar…** | Kaydet penceresi; dosya `date,tool,cost_usd,tokens,active_minutes` ile başlar |
| B9 | ⋮ → **JSON dışa aktar…** | Kaydedilen dosya `{"type":"snapshot"` ile başlar |

## C. Ayarlar (alt bilgide ⚙, ya da `Ctrl+,`)

| # | Adım | Beklenen |
|---|---|---|
| C1 | Yedi sayfa var mı | Genel · Panel · Düzen · Limitler · Para · Araçlar · Tepsi; kum zemin üstünde siyah cam satırlar |
| C2 | Genel → Dil → **Türkçe** | Pencere ve Ayarlar hemen Türkçe olur (yeniden başlatmadan) |
| C3 | Düzen → Harcama'yı ↑ ile en üste taşı | Genel'de Harcama karosu en üste çıkar |
| C4 | Düzen → Docker'ı **+** ile ekle | Docker kuruluysa Genel'de Docker karosu (proje başına çalışan/toplam); yoksa karo hiç çıkmaz |
| C5 | Düzen → **Varsayılan düzen → Sıfırla** | Sıra ve gizli karolar ilk hâline döner |
| C6 | Panel → "30 günlük dönem" aç | Dönem seçicide **30g** belirir |
| C7 | Para → Para birimi **TRY** | Birkaç saniye içinde tutarlar `₺` ile ("Kur" satırında `1 USD = … TRY · tarih`) |
| C8 | Para → "Kurları her gün indir" kapat, Kur'a `40` yaz | Tutarlar 40 ile çarpılmış; satır "Elle girildi" der |
| C9 | Para → Günlük sınır: bugünkü tutarın biraz altı | Maliyet karosu kırmızıya döner, altta "bütçenin %1xx"; bir masaüstü bildirimi ("Bugünün bütçesi doldu") |
| C10 | Uygulamayı yeniden başlat | Aynı gün için bildirim **tekrar gelmez** |
| C11 | Araçlar → Codex'i kapat | Codex sekmesi ve satırları kalkar |
| C12 | Tepsi → "Karakteri göster" kapat / aç | Tepsi simgesi sabitlenir / geri gelir. "Akıcı animasyon" açıkken karakter her kareyi çizer |
| C13 | Genel → "Girişte başlat" aç | `~/.config/autostart/` içinde bir `.desktop` dosyası oluşur |
| C14 | Genel → Güncellemeler → **Güncellemeleri denetle** | "En güncel sürümü kullanıyorsun." (ya da yeni sürüm varsa İndir) |

## D. Limitler (gizlilik testi, giriş yapmadan)

| # | Adım | Beklenen |
|---|---|---|
| D1 | Ayarlar → Limitler → "Ağ üzerinden canlı kota" aç | Limit karoları "Henüz ölçüm yok" der (bu VM'de Claude/Codex/Antigravity oturumu yok) |
| D2 | 1 dakika bekle, tarayıcıya bak | **Hiçbir tarayıcı sekmesi ya da giriş sayfası açılmamış olmalı** |
| D3 | `burnrate-core quota` | Her sağlayıcı için `"state": "missing"` |
| D4 | Limitler → Claude planı **Pro** | Claude karosunda "tahmin" işaretli pencereler; tahminler bildirim **göndermez** |
| D5 | Limitler → Claude: durum satırı → **İzin ver**, sonra **Geri al** | `~/.claude/settings.json` önce yedeklenip `statusLine` eklenir; Geri al dosyayı bayt bayt geri getirir (`cmp` ile yedeğe karşı) |

Bir tarayıcı açıldıysa ya da bir giriş penceresi çıktıysa bu ciddi bir hatadır: raporda en üste yaz.

## E. Animasyon ve görünüm

| # | Adım | Beklenen |
|---|---|---|
| E1 | Pencereyi kapatıp yeniden aç | Açılış animasyonu her açılışta oynar |
| E2 | GNOME Ayarlar → Erişilebilirlik → "Animasyonlar" kapat, pencereyi aç | İçerik animasyonsuz, hemen görünür |
| E3 | Koyu temada (GNOME Ayarlar → Görünüm → Koyu) pencere | Yine kum zemin ve siyah cam karolar (bilerek, üç platformda aynı) |

## F. Masaüstüne özgü

| # | Adım | Beklenen |
|---|---|---|
| F1 | GNOME'da AppIndicator eklentisini kapat (`gnome-extensions disable …`) | Tepsi simgesi kaybolur, pencere yine açılabilir; eklentiyi geri aç |
| F2 | (İsteğe bağlı) Giriş ekranında dişliden "Ubuntu on Xorg" seçip A1–B3 | Aynı davranış |

## G. Gerçek kayıt (ajan Gemini CLI ya da Antigravity ise)

| # | Adım | Beklenen |
|---|---|---|
| G1 | Uygulamayı deneme değişkenleri **olmadan** aç (Çık, sonra Etkinlikler → Burnrate) | Araçlar kartında ajanın kendi oturumu görünür (Gemini CLI ya da Antigravity satırı, sıfırdan büyük token) |
| G2 | Ajan çalışırken tepsi simgesine bak | Claude karakteri çalışır, durunca uyur; pencere başlığındaki hap **Çalışıyor** olur |
| G3 | Pencere kapalıyken ajan çalışsın, tepsiden aç | Panel çalışan aracın sekmesinde açılır (Panel → "Çalışan araçla aç" açıksa) |
