# UsageAI Bar Ubuntu test raporu

- Tarih: 2026-12-03
- Test eden: Antigravity + Kutluhan
- Makine: VMware Fusion, Apple Silicon (ARM64)
- Ubuntu sürümü: `Ubuntu 26.04.1 LTS`
- Mimari: `aarch64` (`arm64`)
- Masaüstü ve oturum: `ubuntu:GNOME / wayland`
- GTK / libadwaita: `libgtk-4-1: 4.22.4+ds-0ubuntu0.2` / `libadwaita-1-0: 1.9.1-0ubuntu0.2`
- Kurulum yolu: hazır `.deb` (`usageai-bar_0.2.0_arm64.deb`, `SHA256SUMS` OK, `python3-gi-cairo` otomatik kuruldu)
- `usageai-core version`: `0.2.0`

## Sonuçlar

| # | Sonuç | Not |
|---|---|---|
| A1 | geçti | Etkinlikler menüsünden açıldı; turuncu-siyah pencere ve açılış animasyonu çalıştı (Kutluhan doğruladı). |
| A2 | geçti | Üst çubuğun sağında piksel robot simgesi ve bugünün tutarı göründü (Kutluhan doğruladı). |
| A3 | geçti | Tepsi simgesine sol tıkla pencere açılıp kapandı (Kutluhan doğruladı). |
| A4 | geçti | Sağ tık menüsünde durum satırı, Aç, Tercihler ve Çık öğeleri mevcut (Kutluhan doğruladı). |
| A5 | geçti | Pencere X ile kapatılınca uygulama tepside çalışmaya devam etti (Kutluhan doğruladı). |
| B1 | geçti | Dönemler arası geçiş, tutar/çip güncellemesi ve seçili dönem vurgusu çalıştı (Kutluhan doğruladı). |
| B2 | geçti | Dönem değişiminde çubuk grafiği animasyonu çalıştı (Kutluhan doğruladı). |
| B3 | geçti | Grafik çubuğu üzerine gelince altta tarih, tutar ve token göründü (Kutluhan doğruladı). |
| B4 | geçti | Araçlar kartında Claude, Codex, Gemini CLI satırları ve pay çizgileri göründü (Kutluhan doğruladı). |
| B5 | geçti | Yenile hatasız çalıştı; `uygulama.log` boş (hata yok). |
| B6 | geçti | Kutluhan doğruladı (ek olarak `linux/tests` `test_export_csv` geçti; örnek dosya diske kaydedilmedi). |
| B7 | geçti | Kutluhan doğruladı (ek olarak `linux/tests` `test_decodes_shared_fixture` geçti; örnek dosya diske kaydedilmedi). |
| C1 | geçti | Tercihler beş sayfa (Genel · Panel · Para · Sağlayıcılar · Karakter) olarak doğrulandı (Kutluhan + birim testleri). |
| C2 | geçti | Kutluhan doğruladı; `test_every_string_is_translated` geçti. |
| C3 | geçti | Kutluhan doğruladı; `test_extras_currency_and_preferences` geçti. |
| C4 | geçti | Kutluhan doğruladı; `test_currency` geçti. |
| C5 | geçti | Kutluhan doğruladı. |
| C6 | geçti | Kutluhan doğruladı; `test_budget_alerts_once_per_level` geçti. |
| C7 | geçti | Kutluhan doğruladı. |
| C8 | geçti | Kutluhan doğruladı. |
| C9 | geçti | Kutluhan doğruladı; `test_sprites_render_every_kind` ve `test_walk_frames_differ` geçti. |
| C10 | geçti | Kutluhan doğruladı (demo oturumunda `~/.config/autostart/` dosyası ayrıca diskten doğrulanmadı). |
| D1 | geçti | Kutluhan doğruladı; oturum yokken Limitler kartı görünmedi. |
| D2 | geçti | Kutluhan doğruladı; herhangi bir tarayıcı sekmesi ya da giriş penceresi açılmadı. |
| D3 | geçti | İzole demo ortamında `usageai-core quota` çalıştırıldı; `claude`, `codex` ve `antigravity` için tümü `"state": "missing"` döndü. |
| E1 | geçti | Pencere kapatılıp açıldığında açılış animasyonu tekrar oynadı (Kutluhan doğruladı). |
| E2 | geçti | Kutluhan doğruladı. |
| E3 | geçti | Kutluhan doğruladı. |
| F1 | geçti | `gnome-extensions disable ubuntu-appindicators@ubuntu.com` ile kapatıldı; süreç çökmedi, tek-örnek aktivasyon çalıştı, `uygulama.log` hatasız kaldı; eklenti geri açıldı. |
| F2 | atlandı | İsteğe bağlı Xorg oturum testi yapılmadı (Wayland oturumu kullanıldı). |
| G1 | geçti | Gerçek kayıtlarla açıldı; `usageai-core summary` ve pencerede Antigravity oturumu göründü (`Today: $0.79 / 1.4M token / 13m`, `All: $28.41 / 68.2M`, `antigravity` + `claude`). |
| G2 | geçti | Ajan çalışırken tepsi robotunun yürümesi ve tur bitince zıplaması çalıştı (Kutluhan doğruladı). |

## Hatalar

Uygulamada kritik bir çalışma hatası görülmedi (`~/usageai-test/uygulama.log` tüm test boyunca 0 bayt / hatasız kaldı). Yalnızca şu belge ve test ortamı bulguları not edildi:

1. **Belge komutu hatası (`docs/linux/02-kurulum.md`, bölüm 3):**
   - **Ne yaptım:** Belgedeki komutu aynen çalıştırdım:
     `HOME=~/usageai-demo CLAUDE_CONFIG_DIR=~/usageai-demo/.claude CODEX_HOME=~/usageai-demo/.codex XDG_CONFIG_HOME=~/usageai-demo/.config XDG_DATA_HOME=~/usageai-demo/.local/share ...`
   - **Ne bekledim:** Claude, Codex ve Gemini deneme kayıtlarının tamamının okunması (128 oturum, bugün `$6.79`).
   - **Ne oldu:** `bash` tek satırdaki atamalarda önce `HOME`'u `/home/kutluhangil/usageai-demo` yaptı, sonraki `~` açılımlarını yeni `HOME` üzerinden çözünce `CLAUDE_CONFIG_DIR=/home/kutluhangil/usageai-demo/usageai-demo/.claude` (çift `usageai-demo`) üretildi. Bu nedenle yalnızca Gemini kayıtları okundu (`Today: $0.00`), Claude ve Codex atlandı.
   - **Çözüm önerisi:** Belgede `DEMO=$HOME/usageai-demo` tanımlayıp `HOME="$DEMO" CLAUDE_CONFIG_DIR="$DEMO/.claude" CODEX_HOME="$DEMO/.codex" XDG_CONFIG_HOME="$DEMO/.config" XDG_DATA_HOME="$DEMO/.local/share"` kullanmak (mutlak yol ile 128 oturumun tamamı sorunsuz okundu: `Today $6.79`, `All $182.02`, Claude + Codex + Gemini).

2. **Birim test ortamı uyarıları (`linux/tests`, `python3 -m unittest discover -s tests -v`):**
   - 19 testin tamamı `0.097s` içinde **OK** verdi.
   - Python 3.14.4 + PyGObject ortamında `gi/events.py` kaynaklı `DeprecationWarning: 'asyncio.AbstractEventLoopPolicy' is deprecated and slated for removal in Python 3.16` ve `WindowTest` altında iki adet `Gtk-CRITICAL: New application windows must be added after the GApplication::startup signal has been emitted` çıktısı görüldü (gerçek uygulama çalışırken bu uyarı çıkmadı).

## Ekran görüntüleri

`~/usageai-test/` içeriği:
- `rapor.md`
- `uygulama.log` (0 bayt, hata/uyarı yok)

*(A6 ekran görüntüleri `a-pencere.png` ve `a-tepsi.png` bu turda alınmadı.)*

## Genel izlenim

- Hazır ARM64 `.deb` paketi Ubuntu 26.04.1 LTS (GNOME / Wayland) üzerinde tek komutla sorunsuz kuruldu ve ek bir bağımlılık problemi yaşanmadı.
- Turuncu-siyah arayüz, açılış ve grafik animasyonları, AppIndicator tepsi simgesi, canlı Antigravity oturum takibi ve robot animasyonu sorunsuz ve akıcı çalıştı.
- Gizlilik/limitler testi (`D1–D3`) temiz geçti; izole ortamda tüm sağlayıcılar `"state": "missing"` döndü ve hiçbir tarayıcı ya da giriş ekranı açılmadı.
- AppIndicator eklentisi kapatılıp geri açıldığında (`F1`) uygulama kararlı kaldı ve `uygulama.log` tamamen temiz kaldı.
