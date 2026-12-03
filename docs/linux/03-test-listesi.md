# 04 · Test listesi

Her maddeyi dene, sonucu [rapor-sablonu.md](rapor-sablonu.md)'ye **geçti / kaldı / atlandı**
olarak yaz. "Kaldı" ise ne gördüğünü, hata çıktısını ve ekran görüntüsünü ekle.

Hazırlık: uygulama [02-kurulum.md](02-kurulum.md)'deki deneme kayıtlarıyla açık olsun
(gerçek araç kullanıyorsan onlarla). Ekran görüntüsü: `PrtSc` (Kutluhan alır).
Görsel maddelerde (simge, animasyon, renk) ajan Kutluhan'a ne yapacağını söyler ve gördüğünü sorar.
Hepsini `~/usageai-test/` klasörüne kaydet.

## A. Açılış ve tepsi

| # | Adım | Beklenen |
|---|---|---|
| A1 | Uygulamalar menüsünden **UsageAI Bar**'ı aç | Turuncu-siyah pencere açılır; içerik yukarıdan hafifçe kayarak sırayla belirir |
| A2 | Üst çubuğun sağına bak (saatin, ses/ağ simgelerinin yanı) | Piksel bir robot simgesi ve yanında bugünün tutarı (ör. `$12.40`) |
| A3 | Simgeye sol tıkla | Pencere açılır/kapanır |
| A4 | Simgeye sağ tıkla | Menü: durum satırı, Aç, Tercihler, Çık |
| A5 | Pencereyi kapat (X) | Uygulama tepside kalır (Tercihler'de "Tepside çalışmaya devam et" açıksa) |
| A6 | Ekran görüntüsü: `a-pencere.png`, `a-tepsi.png` | |

## B. Pencere

| # | Adım | Beklenen |
|---|---|---|
| B1 | Bugün · Hafta · Ay · Yıl · Tümü arasında geç | Büyük tutar ve çipler değişir; seçili dönem hap şeklinde vurgulanır |
| B2 | Dönem değiştirince grafiğe bak | Çubuklar alttan yukarı, soldan sağa sırayla büyür |
| B3 | Fareyi grafikteki bir çubuğun üstünde gezdir | Altta tarih, tutar ve token yazar |
| B4 | Araçlar kartı | Claude, Codex, Gemini CLI satırları; altında renkli pay çizgileri dolarak gelir |
| B5 | Menü (☰) → **Yenile** ya da `Ctrl+R` | Hata vermez, veriler yeniden okunur |
| B6 | Menü → **CSV dışa aktar…** | Kaydet penceresi; dosya `date,tool,cost_usd,tokens,active_minutes` ile başlar |
| B7 | Menü → **JSON dışa aktar…** | Kaydedilen dosya `{"type":"snapshot"` ile başlar |

## C. Tercihler (menü → Tercihler, ya da `Ctrl+,`)

| # | Adım | Beklenen |
|---|---|---|
| C1 | Beş sayfa var mı | Genel · Panel · Para · Sağlayıcılar · Karakter |
| C2 | Genel → Dil → **Türkçe**, uygulamayı kapatıp aç | Tüm metinler Türkçe |
| C3 | Panel → tüm "Ek bölümler"i aç | Pencerede: dönem seçicide **30g**, Projeler kartı, kayıt dosyaları satırı; Araçlar satırına tıklayınca ayrıntı açılır |
| C4 | Para → Para birimi **TRY** | Birkaç saniye içinde tutarlar `₺` ile görünür ("Kur" satırında `1 USD = … TRY · tarih`) |
| C5 | Para → "Kurları her gün indir" kapat, Kur'a `40` yaz | Tutarlar 40 ile çarpılmış görünür; satır "Elle girildi" der |
| C6 | Para → Günlük sınır: bugünkü tutarın biraz altı | Bir dakika içinde pencerede kırmızı "bütçenin %1xx" çipi ve bir masaüstü bildirimi ("Bugünün bütçesi doldu") |
| C7 | Uygulamayı yeniden başlat | Aynı gün için bildirim **tekrar gelmez** |
| C8 | Sağlayıcılar → Codex'i kapat | Codex satırı pencereden kalkar |
| C9 | Karakter → Orbit / Çubuklar / Yok | Tepsi simgesi değişir |
| C10 | Genel → "Girişte başlat" aç | `~/.config/autostart/` içinde bir `.desktop` dosyası oluşur |
| C11 | Genel → Güncellemeler → **Güncellemeleri denetle** | "En güncel sürümü kullanıyorsun." (veya yeni sürüm varsa İndir düğmesi) görünür |

## D. Limitler (gizlilik testi, giriş yapmadan)

| # | Adım | Beklenen |
|---|---|---|
| D1 | Panel → Limitler → "Abonelik limitlerini göster" aç | Pencerede **Limitler kartı görünmez** (bu VM'de Claude/Codex/Antigravity oturumu yok) |
| D2 | 1 dakika bekle, tarayıcıya bak | **Hiçbir tarayıcı sekmesi ya da giriş sayfası açılmamış olmalı** |
| D3 | `usageai-core quota` | Her sağlayıcı için `"state": "missing"` |

Bir tarayıcı açıldıysa ya da bir giriş penceresi çıktıysa bu ciddi bir hatadır: raporda en üste yaz.

## E. Animasyon ve görünüm

| # | Adım | Beklenen |
|---|---|---|
| E1 | Pencereyi kapatıp yeniden aç | Açılış animasyonu her açılışta oynar |
| E2 | GNOME Ayarlar → Erişilebilirlik → "Animasyonlar" kapat, pencereyi aç | İçerik animasyonsuz, hemen görünür |
| E3 | Açık temada (Ayarlar → Görünüm → Açık) pencere | Yine koyu turuncu-siyah kalır (bilerek) |

## F. Masaüstüne özgü

| # | Adım | Beklenen |
|---|---|---|
| F1 | GNOME'da AppIndicator eklentisini kapat (`gnome-extensions disable …`) | Tepsi simgesi kaybolur, pencere yine açılabilir; eklentiyi geri aç |
| F2 | (İsteğe bağlı) Giriş ekranında dişliden "Ubuntu on Xorg" seçip A1–B3 | Aynı davranış |

## G. Gerçek kayıt (ajan Gemini CLI ya da Antigravity ise)

| # | Adım | Beklenen |
|---|---|---|
| G1 | Uygulamayı deneme değişkenleri **olmadan** aç (Çık, sonra Etkinlikler → UsageAI Bar) | Araçlar kartında ajanın kendi oturumu görünür (Gemini CLI ya da Antigravity satırı, sıfırdan büyük token) |
| G2 | Ajan çalışırken tepsi simgesine bak | Robot yürür; ajanın turu bitince bir kez zıplar |
