# Tokenjutsu: Mac App Store sürümü

2026-12-31'e kadar adı Burnrate Lite idi; klasör ve modül adlarında (`app/Lite`, `LiteUI`) “Lite” kaldı.

Karar (2026-12-27): asıl Burnrate mağaza dışında, Developer ID imzalı ve Apple onaylı dağıtılır. Mağaza
için aynı koddan ayrı, küçük bir uygulama çıkar. Asıl sürümden hiçbir özellik eksilmez.

## Sandbox denemesi (2026-12-27, M6, macOS 27.3)

Ad-hoc imzalı, sandbox'lı küçük bir deneme uygulaması `MacMonitor` ve `burnrate-core` ile çalıştırıldı.

| Konu | Sandbox içinde |
|---|---|
| İzinsiz `~/.claude` | Kapalı |
| Kullanıcının verdiği `~/.claude`, `~/.codex` | Uygulama ve alt süreç `burnrate-core` okuyor; kalıcı yer imi (bookmark) oluşuyor |
| Uyanık tut (kahve tuşu) | Çalışıyor |
| CPU, çekirdekler, bellek, diskler, disk hızı, ağ, GPU yüzdesi, termal durum | Geliyor |
| Süreç listesi, fan, güç (W), GPU sıcaklığı, SMART | Gelmiyor |
| CPU sıcaklığı | Geliyor ama özel API (`IOHIDEventSystemClient`); mağaza sürümünde kullanılamaz |

Klasör seçme penceresi, yer iminin yeniden açılışta çalışması ve Antigravity veritabanlarının salt okunur
izinle okunması gerçek Lite uygulamasında denendi (2026-12-27): çalışıyor, bugünün tutarı asıl Burnrate ile aynı.

## Tasarım (2026-12-27, ikinci sürüm)

İlk sürüm kullanımı hava durumu olarak çiziyordu; Kutluhan konuyla ilgisiz bulduğu için kaldırıldı. Koyu levha,
nokta matrisi ve ayarlar penceresi kaldı.

- **Ekran (Token Dövüşü, 2026-12-30; 2026-12-27'de seçilen "City"nin yerine):** üstte ince şerit (her aracın puanı, 5 saat ve
  7 gün limiti), son yedi günün kazananları bayrak olarak, altında dövüş sahnesi, en altta toplam.
- **Kurallar:** 100 bin token bir puan. Günü en çok token kullanan kazanır; öbür dönemlerde kazanılan günler sayılır. İki okuma
  arasında harcanan token bir vuruştur: 250 bine kadar yumruk, 250 binden sonra aracın kendi saldırısı, 800 binden sonra ultra (en çok
  20 saniyede bir). Her alt ajan aynı karakterden bir tane daha demektir (en çok dört). Arada kalan kovalamaca hiçbir şey saymaz.
- **Karakter animasyonu (2026-12-30):** karakterler büyümeden eklem kazandı (`Puppet`): yirmi hareket (koşu, sıçrama, yumruk, tekme, aparkat,
  çakma, blok, takla…). 120 bin token üstü yumruk serisi havada biter; özel saldırının ikinci türü topaç gibi dönmedir.
- **Ultralar:** araç türü başına iki tane (cehennem topu, meteor; hiper ışın, yörünge vuruşu; kara delik, zaman durdu). 800 bin tokenlik tek vuruş
  ya da dolan enerji çubuğu (4 milyon token, sahnenin altında) başlatır; arası en az 20 saniye, öfkede 12. Rakibin enerjisi varsa ışınlar çarpışır.
  Alt ajanlar güç verir. Canı %30'un altına inen dövüşçü bir kez "GAZAP"a girer: 8 saniye daha hızlı.
- **Fare:** tıklama vurur, beşinci hızlı tıklamada dövüşçü ekran camını yumruklar; sürükleyip bırakmak fırlatır; boşluk yıldırım, güneş ya da ay
  yıldız yağmuru. Hiçbiri can götürmez, puan yazmaz (testle sabit). Uyuyana vurunca birkaç saniye uyanır.
- **İlk okuma:** loglar okunurken (ilk kurulumda yaklaşık bir dakika) sıfır yerine yüzde görünür, dövüşçüler ısınır.
- **Haller:** 5 saat limitinin %90'ından sonra öfke, limit dolunca yerde, yenilenince patlayarak kalkış; kombo sayacı (bir dakika
  susunca biter); lider değişince alev yavaş çekimde geçer; çıktısı milyon token başına 15 dolar ve üstü modelde altın aura; 23.00'ten
  sonra kızıl ay ve yükselen lav, puanlar yakınsa "SON RAUNT". Gece yarısı ya da ondan sonraki ilk açılışta tören: en sert vuruş,
  en uzun kombo, tıklayınca paylaşılacak resim. Dünün kazananı taç, geçen haftanınki (pazartesi-pazar) kemer takar. Bayraklara
  tıklayınca dünün töreni yeniden oynar. Arena her gün değişir (volkan, buz, uzay); gündüz güneş, gece ay.
- **Limit bildirimi (2026-12-30):** isteğe bağlı, yerel; bir limitin %90'ı dolunca pencere başına bir kez.
- **Masaüstü widget'ı (2026-12-30):** `TokenjutsuWidget`; küçük ve geniş boy, puanlar, limitler ve sahne. Veriyi uygulamanın yazdığı
  `widget.json`'dan alır (uygulama grubu `524A9HK5YP.io.github.kutluhangil.Tokenjutsu`; grup yalnız takım imzalı derlemede çalışır).
- **Haftalık kart (2026-12-31):** geçen haftanın ya da bu haftanın kazananı, günlerin bayrakları, araç başına token ve maliyet, en sert vuruş,
  patronun hâli; paylaş, kopyala, kaydet. Maliyet gizlenebilir.
- **Seviye ve rozetler (2026-12-31):** seviye = √(toplam token / 2 milyon) + 1, en çok 99. Kuşaklar 5, 10, 15, 20, 30, 40 ve 50. seviyede; şampiyonun
  altın kemeri önce gelir. Renkler gümüş (10), altın (25), prizma (50): yalnız gövde değişir, efektler aracın renginde kalır. On iki rozet; kazanılan
  geri alınmaz. İlk açılışta eskiler sessizce yazılır, yenisi sahnede bantla duyurulur.
- **Haftalık patron (2026-12-31):** canı, son dört kullanılan haftanın ortalama token'ı (en az 20 milyon, geçmiş yoksa 50 milyon). Üç dev haftayla sırayla
  gelir. Sahnenin arkasında gölge olarak durur; panel açıldıktan 9 saniye sonra ve sonra yaklaşık 80 saniyede bir herkes birlikte saldırır, sonunda ortak
  ışın atılır. Vuruşu kimsenin canını azaltmaz. Hedef dolunca bir kez yıkılır, pazartesi yenisi gelir.
- **Saklanan (`UserDefaults`):** son 14 günün en sert vuruşu ve en uzun kombosu, seviyeler, rozetler, son devrilen patronun haftası; kazananlar her açılışta loglardan hesaplanır.
- **Karakterler:** çalışan araç dövüşür, çalışmayan köşesinde uyur: tilki (Claude Code), robot (Codex),
  uçan daire (Antigravity), tavşan (Gemini CLI), penguen (Copilot CLI). En çok üç araç görünür, çalışan önce gelir.
  Karakterler özgündür: asıl uygulamanın maskotu ve araç logoları marka riski yüzünden Lite'a girmez.
- **Menü çubuğu:** aynı karakter, bugünün tutarı ve durum sözü. Zamanlayıcı yalnız bir araç çalışırken döner.
- **Panel:** dönem sekmeleri, ekran, sıfırlanma satırı, araçlar, alt çubuk; yaklaşık 570 pt. Token, aktif süre, oturum ve rozet
  kutuları panel uzadığı için kaldırıldı.
- **Limitler:** Codex ve Antigravity loglardan. Claude'unki, Claude Code'un kendi kaydından (`~/.claude.json`, yalnız limit yüzdeleri ve
  sıfırlanma saatleri; Kutluhan onayladı, 2026-12-30); dosya izni ayrı ve bir kez istenir. İzin yoksa ve plan seçiliyse `--plan` ile
  tahmin edilir ve `~` ile işaretlenir; tahmin %100'ü aşarsa plan yanlış demektir, sayı yerine "limit bilinmiyor" yazar.
- **Retro ekler:** tur bitince altın, dört ekran (renkli, kehribar, yeşil, buz).
- Panel kapalıyken sahne çizilmez. Hareketi Azalt açıksa karakterler durur. Kimse çalışmıyorsa sahne saniyede iki kare bile çizmez.

## Lite'ta ne var, ne yok

- **Var:** token, maliyet ve süre (Claude Code, Codex, Antigravity, Gemini, Copilot), loglardan ve `~/.claude.json`'dan okunan limitler, plana göre Claude limiti tahmini,
  CPU ve bellek, uyanık tut, üç para birimi, örnek veri (inceleyici ve aracı olmayanlar için).
- **Yok:** sıcaklık, fan, güç, SMART, süreç listesi, Docker, ağdan canlı kota, Claude status line hook'u, GitHub
  güncelleme denetimi, asıl uygulamanın maskotu ve araç logoları.
- Olmayan özellikler derlemeye hiç girmez: ayrı çekirdek (`cmd/tokenjutsu-core`), ayrı paketler (`LiteUI`,
  `MacVitals`). `scripts/appstore-lite.sh` bunu bitmiş ikilide denetler.

## Durum

- [x] Uygulama, izin ekranı, ayarlar, TR / EN, testler, simge, gizlilik bildirimi (`PrivacyInfo.xcprivacy`)
- [x] Mağaza paketi: `scripts/appstore-lite.sh` → Apple Distribution imzalı `Tokenjutsu.pkg`
- [x] Mağaza metinleri, inceleme notu, ekran görüntüleri (`docs/lite/`), gizlilik ve destek sayfaları (`site/public/tokenjutsu/`)
- [x] Yayın rehberi ve Sign in with Apple belgesiyle karşılaştırma (2026-12-30): yaş derecesi 13+ oldu (sürekli çizgi film şiddeti); hesap olmadığı
  için Sign in with Apple gerekmiyor; metin sınırları, ekran görüntüsü boyu, gizlilik ve destek sayfaları uygun
- [x] Yayın denetimi (2026-12-31): bulgular, raporlar ve adımlar `docs/release-audit/`
- [x] Ad (2026-12-31): "Tokenjutsu: AI Limits & Usage"; paket kimliği, simge, metinler, site ve görseller değişti. Mağaza sayfası İngilizce, uygulama
  Türkçe ve İngilizce; para birimi Mac'in bölgesine göre başlar, panel menüsünden dolar, euro ya da lira seçilir
- [ ] App Store Connect kaydı, `scripts/appstore-lite.sh --upload`, incelemeye gönderme

## Riskler

- İnceleyici, başka uygulamaların loglarını okumayı ya da ürün adlarını sorgulayabilir. İzni kullanıcının
  vermesi ve adların yalnız aracı tanımlaması savunmamız; onay garanti değil.
