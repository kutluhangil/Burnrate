# 03 · Test listesi

Her maddeyi dene, sonucu [rapor-sablonu.md](rapor-sablonu.md)'ye **geçti / kaldı / atlandı**
olarak yaz. "Kaldı" ise ne gördüğünü ve ekran görüntüsünü ekle.

Hazırlık: uygulama [02-kurulum.md](02-kurulum.md)'deki deneme kayıtlarıyla açık olsun (gerçek
araç kullanıyorsan onlarla). Ekran görüntüleri `%USERPROFILE%\usageai-test\` klasörüne.
Görsel maddelerde (simge, animasyon, renk) ajan Kutluhan'a ne yapacağını söyler ve gördüğünü sorar.

## A. Tepsi ve açılış

| # | Adım | Beklenen |
|---|---|---|
| A1 | Görev çubuğunun sağ ucuna, saatin soluna bak; yoksa `^` okuna tıkla | Piksel bir robot simgesi. Görev çubuğunda UsageAI Bar düğmesi **yok** (doğru davranış) |
| A2 | Fareyi simgenin üstünde tut | İpucu: `UsageAI Bar` ve altında `Bugün ~$12,40 · 34M token` gibi bir satır |
| A3 | Simgeye sol tıkla | Panel simgenin üstünde açılır: turuncu-siyah, yukarıdan hafifçe büyüyerek "hiçten" belirir, bölümler sırayla gelir |
| A4 | Panelin dışına tıkla | Panel kapanır |
| A5 | Tekrar sol tıkla | Açılış animasyonu yeniden oynar |
| A6 | Simgeye sağ tıkla | Menü: durum satırı (soluk), UsageAI Bar'ı Aç, Ayarlar…, Yenile, Çık |
| A7 | Ekran görüntüsü: `a-panel.png`, `a-menu.png` | |

## B. Panel

| # | Adım | Beklenen |
|---|---|---|
| B1 | Bugün · Hafta · Ay · Yıl · Tümü arasında geç | Seçim hapı kayarak yer değiştirir; büyük tutar sayarak yeni değere gider |
| B2 | Dönem değişince grafiğe bak | Çubuklar alttan yukarı, soldan sağa sırayla büyür (hafif yaylanır) |
| B3 | Fareyi bir çubuğun üstünde gezdir | Grafiğin altında tarih, tutar ve token |
| B4 | Araçlar kartı | Claude, Codex, Gemini CLI satırları; altındaki renkli çizgiler dolarak gelir |
| B5 | Alt satırdaki ↻ (Yenile) ya da `Ctrl+R` | Simge bir tur döner; birkaç saniye içinde "Güncellendi" saati yenilenir |
| B6 | Alt satırdaki ⋯ → **CSV dışa aktar…** | Kaydet penceresi; dosya Not Defteri'nde `date,tool,cost_usd,tokens,active_minutes` ile başlar |
| B7 | ⋯ → **JSON dışa aktar…** | Kaydedilen dosya `{"type":"snapshot"` ile başlar |
| B8 | Panel açıkken `Esc` | Panel kapanır |

## C. Ayarlar (paneldeki ⚙, tepsi menüsündeki **Ayarlar…** ya da `Ctrl+,`)

| # | Adım | Beklenen |
|---|---|---|
| C1 | Ayarlar açılınca | Panel sola kayar, ayarlar sağdan gelir; kartlar sırayla belirir. Sekmeler: Genel · Panel · Para · Sağlayıcılar |
| C2 | Genel → Dil → **Türkçe**, sonra **English**, sonra **Türkçe** | Metinler anında değişir; tepsi menüsü ve ipucu da |
| C3 | Panel → dört "Ek bölüm"ü aç, ‹ ile panele dön | Dönem seçicide **30g**, Projeler kartı, altta "Kayıt dosyaları" satırı; Araçlar satırına tıklayınca ayrıntı açılır |
| C4 | Para → **TRY** | Birkaç saniye içinde tutarlar `₺` ile ("Kur" satırında `1 USD = … TRY · tarih`) |
| C5 | Para → "Kurları her gün indir" kapat, Kur'a `40` yaz | Tutarlar 40 ile çarpılmış; satır "Elle girildi" der |
| C6 | Para → Günlük sınır: bugünkü tutarın biraz altı | Bir dakika içinde panelde kırmızı "bütçenin %1xx" çipi ve sağ altta bir Windows bildirimi ("Bugünün bütçesi doldu") |
| C7 | Uygulamayı Çık ile kapatıp yeniden aç | Aynı gün için bildirim **tekrar gelmez** |
| C8 | Sağlayıcılar → Codex'i kapat | Codex satırı panelden kalkar, Sağlayıcılar'da "Kapalı" yazar |
| C9 | Genel → Karakter → Orbit / Çubuklar / Sabit | Tepsi simgesi değişir |
| C10 | Genel → İpucunda görünen → Bu haftaki tutar | Tepsi ipucu haftalık tutarı gösterir |
| C11 | Genel → "Girişte başlat" aç | `reg query HKCU\Software\Microsoft\Windows\CurrentVersion\Run /v "UsageAI Bar"` bir satır döndürür; oturumu kapatıp açınca simge kendiliğinden gelir |
| C12 | Genel → Güncellemeler → **Güncellemeleri denetle** | "En güncel sürümü kullanıyorsun." (veya yeni sürüm varsa İndir düğmesi) görünür |
| C13 | Ekran görüntüsü: `c-ayarlar-genel.png`, `c-ayarlar-para.png` | |

## D. Limitler (gizlilik testi, giriş yapmadan)

| # | Adım | Beklenen |
|---|---|---|
| D1 | Panel → Limitler → "Abonelik limitlerini göster" aç | Panelde **Limitler kartı görünmez** (bu VM'de Claude/Codex/Antigravity oturumu yok) |
| D2 | 1 dakika bekle | **Hiçbir tarayıcı penceresi ya da giriş sayfası açılmamış olmalı** |
| D3 | `& "$env:LOCALAPPDATA\Programs\UsageAI Bar\usageai-core.exe" quota` | Her sağlayıcı için `"state": "missing"` |

Bir tarayıcı açıldıysa ya da giriş penceresi çıktıysa bu ciddi bir hatadır: raporda en üste yaz.

## E. Görünüm ve sistem

| # | Adım | Beklenen |
|---|---|---|
| E1 | Ayarlar (Windows) → Kişiselleştirme → Renkler → **Açık** mod | Tepsi simgesi koyu çizilir ve görünür kalır; panel yine turuncu-siyah |
| E2 | Ayarlar (Windows) → Erişilebilirlik → Görsel efektler → **Animasyon efektleri kapalı** | Panel animasyonsuz, hemen açılır |
| E3 | Ekran ölçeğini %150 yap (Ayarlar → Sistem → Ekran) | Panel ve simge bulanık değil, keskin |
| E4 | Görev Yöneticisi → Ayrıntılar | `UsageAI Bar.exe` ve `usageai-core.exe` var; ikincisinin konsol penceresi **yok** |
| E5 | Tepsi → Çık | İkisi de kapanır (Görev Yöneticisi'nde kalmaz) |
| E6 | Uygulamayı iki kez başlat | İkinci açılış yeni simge eklemez, yalnız paneli açar |
| E7 | Kaldır (02'deki "Kaldırma") | Başlat menüsü kısayolu ve Yüklü uygulamalar girdisi gider |

## G. Gerçek kayıt (ajan Gemini CLI ya da Antigravity ise)

| # | Adım | Beklenen |
|---|---|---|
| G1 | Uygulamayı deneme değişkenleri **olmadan** aç (Çık, sonra Başlat → UsageAI Bar) | Araçlar kartında ajanın kendi oturumu görünür (Gemini CLI ya da Antigravity satırı, sıfırdan büyük token) |
| G2 | Ajan çalışırken tepsi simgesine bak | Robot yürür; ajanın turu bitince bir kez zıplar |
