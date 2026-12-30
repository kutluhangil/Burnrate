# Burnrate Lite: Mac App Store sürümü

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

- **Ekran (Kutluhan beş mock içinden "City"yi seçti, 2026-12-27):** üstte her aracın 5 saat ve 7 gün limiti, altında günlerin
  harcaması ev ev şehir silueti (14 gün; ay ve üstünde 42 gün, üstüne gelince o günün tutarı), sokakta karakterler, en altta toplam.
- **Karakterler:** her araç kendi limitinin altında durur; çalışıyorsa çalışır, değilse uyur: tilki (Claude Code), robot (Codex),
  uçan daire (Antigravity), tavşan (Gemini CLI), penguen (Copilot CLI). En çok üç araç görünür, çalışan önce gelir.
  Karakterler özgündür: asıl uygulamanın maskotu ve araç logoları marka riski yüzünden Lite'a girmez.
- **Menü çubuğu:** aynı karakter, bugünün tutarı ve durum sözü. Zamanlayıcı yalnız bir araç çalışırken döner.
- **Panel:** dönem sekmeleri, ekran, sıfırlanma satırı, araçlar, alt çubuk; yaklaşık 570 pt. Token, aktif süre, oturum ve rozet
  kutuları panel uzadığı için kaldırıldı.
- **Limitler:** Codex ve Antigravity loglardan. Claude'unki, Claude Code'un kendi kaydından (`~/.claude.json`, yalnız limit yüzdeleri ve
  sıfırlanma saatleri; Kutluhan onayladı, 2026-12-30); dosya izni ayrı ve bir kez istenir. İzin yoksa ve plan seçiliyse `--plan` ile
  tahmin edilir ve `~` ile işaretlenir; tahmin %100'ü aşarsa plan yanlış demektir, sayı yerine "limit bilinmiyor" yazar.
- **Retro ekler:** tur bitince altın, dört ekran (renkli, kehribar, yeşil, buz).
- Panel kapalıyken sahne çizilmez. Hareketi Azalt açıksa karakterler durur.

## Lite'ta ne var, ne yok

- **Var:** token, maliyet ve süre (Claude Code, Codex, Antigravity, Gemini, Copilot), loglardan ve `~/.claude.json`'dan okunan limitler, plana göre Claude limiti tahmini,
  CPU ve bellek, uyanık tut, üç para birimi, örnek veri (inceleyici ve aracı olmayanlar için).
- **Yok:** sıcaklık, fan, güç, SMART, süreç listesi, Docker, ağdan canlı kota, Claude status line hook'u, GitHub
  güncelleme denetimi, asıl uygulamanın maskotu ve araç logoları.
- Olmayan özellikler derlemeye hiç girmez: ayrı çekirdek (`cmd/burnrate-lite-core`), ayrı paketler (`LiteUI`,
  `MacVitals`). `scripts/appstore-lite.sh` bunu bitmiş ikilide denetler.

## Durum

- [x] Uygulama, izin ekranı, ayarlar, TR / EN, testler, simge, gizlilik bildirimi (`PrivacyInfo.xcprivacy`)
- [x] Mağaza paketi: `scripts/appstore-lite.sh` → Apple Distribution imzalı `Burnrate Lite.pkg`
- [x] Mağaza metinleri, inceleme notu, ekran görüntüleri (`docs/lite/`), gizlilik ve destek sayfaları (`site/public/lite/`)
- [ ] App Store Connect kaydı, `scripts/appstore-lite.sh --upload`, incelemeye gönderme

## Riskler

- İnceleyici, başka uygulamaların loglarını okumayı ya da ürün adlarını sorgulayabilir. İzni kullanıcının
  vermesi ve adların yalnız aracı tanımlaması savunmamız; onay garanti değil.
