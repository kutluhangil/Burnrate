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

## Tasarım

Kaynak: 21st.dev "Weather" bileşeni (@vijayksingh), SwiftUI ile yeniden yazıldı ve kullanım verisine uyarlandı.

- Koyu levha, içinde 46 × 28 noktalık gökyüzü. Gökyüzü **bu saati kullanıcının olağan saatiyle** karşılaştırır
  (`hourly`, son 35 günün ortancası): Sakin, Hafif, Olağan, Yoğun, Fırtınalı. Güneş, ay evresi ve yıldızlar gerçek saatten.
- Ufuktaki tepeler son 24 saatin kullanımı. Çalışan oturum rüzgâr getirir.
- Altında son altı saat, tek ölçekte yedi gün (araç rengine bölünmüş), loglardaki limitler, CPU / bellek, kahve fincanı.
- Panel kapalıyken hiçbir şey çizilmez. Hareketi Azalt açıksa sahne durur.

## Lite'ta ne var, ne yok

- **Var:** token, maliyet ve süre (Claude Code, Codex, Antigravity, Gemini, Copilot), loglardan okunan limitler,
  CPU ve bellek, uyanık tut, üç para birimi, örnek veri (inceleyici ve aracı olmayanlar için).
- **Yok:** sıcaklık, fan, güç, SMART, süreç listesi, Docker, ağdan canlı kota, Claude status line hook'u, GitHub
  güncelleme denetimi, menü çubuğu karakteri ve araç logoları. Hook olmadığı için Claude limitleri Lite'ta görünmez.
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
