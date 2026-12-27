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

Klasör izni denemede `open` komutuyla verildi. Klasör seçme penceresi ve yer iminin yeniden açılışta
çalışması Faz 1'de gerçek uygulamada denenecek.

## Lite'ta ne var, ne yok

- **Var:** token, maliyet ve süre (Claude Code, Codex, Antigravity, Gemini, Copilot), geçmiş, dışa aktarma,
  loglardan okunan limitler, menü çubuğu karakteri, CPU / bellek / disk / ağ kutuları, kahve tuşu.
- **Yok:** sıcaklık, fan, güç, SMART, süreç listesi, Docker, ağdan canlı kota, Claude status line hook'u,
  GitHub güncelleme denetimi. Hook olmadığı için Claude limitleri Lite'ta görünmez.
- **Farklı:** ilk açılışta klasör seçtirme ekranı; araç logoları yerine renkli nokta ve ad (marka izni gerekmez).

## Fazlar

1. **İzin:** `BurnrateLite` hedefi (`project.yml`), sandbox yetkileri, klasör seçme ekranı, yer imleri,
   çekirdeğe klasör yollarını geçirme (`~/.gemini` ve `~/.copilot` için yeni bayrak ya da ortam değişkeni).
2. **Ayıklama:** olmayan özellikler derlemeye hiç girmez (yalnız arayüzde gizlemek yetmez). `nm` / `strings`
   denetimi ikilide özel API adı, `docker`, `security` ve GitHub adresi kalmadığını doğrular.
3. **Arayüz:** logosuz sekmeler, Lite ayarları, TR / EN metinler, testler.
4. **Mağaza:** gizlilik sayfası, ekran görüntüleri, TR / EN metinler, inceleme notu (neden klasör istiyor,
   örnek loglarla nasıl denenir), arşiv ve yükleme betiği (örnek: Perde `script/appstore.sh`).

## Riskler

- İnceleyici, başka uygulamaların loglarını okumayı ya da ürün adlarını sorgulayabilir. İzni kullanıcının
  vermesi ve adların yalnız aracı tanımlaması savunmamız; onay garanti değil.
- GPU yüzdesi açık IOKit çağrısıyla ama belgelenmemiş alandan geliyor. İtiraz gelirse çıkarılır.
