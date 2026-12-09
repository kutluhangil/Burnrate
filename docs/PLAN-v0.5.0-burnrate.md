# Burnrate — v0.5.0 Planı (Yeni ad, macOS tasarımı, maskot ve oturum paneli)

> Eski ad: **UsageAI Bar**. Bu belge Claude Code'un faz faz uygulaması için yazıldı. Her faz kendi
> doğrulamasıyla biter. Linux ve Windows **tasarım** değişiklikleri, Kutluhan macOS'u gördükten sonra
> ayrı bir planla yapılır; bu planda o iki platforma yalnız yeniden adlandırma ve göç gider.

## Kararlar (Kutluhan, 2026-12-08)
- Yeni ad **Burnrate**: uygulama, repo (`kutluhangil/Burnrate`), proje klasörü
  (`/Volumes/ProjectClaude/Burnrate`), site (`burnrate.kutluhangil.dev`), paket ve binary adları.
- Menü çubuğundaki maskot Kutluhan'ın isteği; "Claude Status Bar" uygulamasındaki gibi kaliteli
  maskot + çalışırken değişen yazılar. `CLAUDE.md`'deki eski "maskot yok" kuralı buna göre güncellendi.
- Önce macOS. Linux/Windows tasarımı, macOS onaylandıktan sonra.

## Faz 0 — Denetim eksikleri ✅
- [x] Gemini oturumunun yaptıklarını anlatan rapor: `docs/RAPOR-v0.4.0.md`.
- [x] `docs/PLAN-v0.4.0.md` başına "Faz 1 animasyonları Lottie maskotuyla değiştirildi" durum notu.
- [x] `CLAUDE.md` maskot kuralı güncellendi.

## Faz 1 — Yeniden adlandırma + veri göçü (3 platform) ✅
Eşleme: `UsageAI Bar` / `UsageAI-Bar` / `UsageAIBar` → `Burnrate`, `usageai-core` → `burnrate-core`,
`usageai_bar` / `usageai-bar` → `burnrate`, `USAGEAI_*` → `BURNRATE_*`,
`io.github.kutluhangil.UsageAIBar` → `io.github.kutluhangil.Burnrate`.
Geçmiş kayıtlar (`docs/PLAN.md`, `docs/PLAN-v0.4.0.md`, test raporları) olduğu gibi kalır.

Göç (kullanıcı verisi kaybolmasın, ilk açılışta bir kez, otomatik):
- [x] core: eski veri/önbellek klasörü varsa ve yenisi yoksa taşınır (`ledger.gob` dahil).
- [x] macOS: eski `io.github.kutluhangil.UsageAIBar` UserDefaults alanı yeni alana kopyalanır.
- [x] Linux: `~/.config/usageai-bar` → `~/.config/burnrate`; eski autostart girdisi yenisiyle değişir.
- [x] Windows: `%APPDATA%\UsageAI-Bar` → `%APPDATA%\Burnrate`; eski Run anahtarı silinip yenisi yazılır.

Doğrulama: tüm test komutları (`CLAUDE.md` tablosu) + macOS build.

## Faz 2 — Dış dünya: repo, klasör, site, beyin (büyük ölçüde ✅)
- [x] GitHub: repo `kutluhangil/Burnrate` (eski adres yönlendiriyor), `origin` ve ana sayfa linki güncellendi.
- [x] Site: yeni tünel `burnrate-site` → `https://burnrate.kutluhangil.dev`, compose `burnrate-site`, yayında.
      nginx, `usageai.kutluhangil.dev` Host'unu yeni adrese 301 ile yönlendirecek şekilde hazır.
- [x] Eski adres DNS'i yeni tünelde (Kutluhan çalıştırdı, 2026-12-08). Kalan: eski (Kutluhan çalıştıracak:
      `cloudflared tunnel route dns --overwrite-dns burnrate-site usageai.kutluhangil.dev`), sonra eski
      `usageai-site` konteynerleri + tüneli kaldır (onayla). Eski token yedeği: `site/deploy/usageai-tunnel.env`.
- [x] Klasör: `/Volumes/ProjectClaude/Burnrate`.
- [x] Beyin: `Projects/Burnrate/Burnrate.md` (`aliases: [UsageAI-Bar]`), wiki linkleri güncellendi.
- [x] İlk Burnrate sürümü (0.5.0) için: `site/src/data/release.ts` → `fileName: "Burnrate"`, `packageName: "burnrate"`;
      `PKGBUILD` `pkgver` 0.5.0; sha256 etiket itilince `scripts/pkgbuild-sum.sh` ile yazılır.

## Faz 3 — macOS menü çubuğu: maskot boyutu ✅
Referans (Kutluhan'ın görseli): maskot menü çubuğu yüksekliğini dolduruyor, gövde ~17pt.
- [x] `scripts/bake-lottie.mjs`: dikey kırpma artık gövdenin üstünden (kare üst sınırlarının %90'lık
      dilimi: başlık, "Zzz" ve çekiç her karede olmadığından efektsiz karelerin üstü gövdeyi verir;
      medyan uyku klibinde başlığa takılıyordu), üstte gövde yüksekliğinin %25'i pay. Yeniden bake:
      `claude` 181×88, `claude-sleep` 128×88; iki klipte gövde aynı boyda, uyku başlığı kısmen kırpılır.
- [x] `MenuBarSprites.size` 22pt; 28pt sınırı kalktı, yuva `slotWidth` = en geniş klip (yazı kaymaz, testli).
- [x] `StatusItemController.hop()`: tur bitince 0,36 sn'lik 3pt zıplama (`SpriteState.lift`); maskot
      kapalıysa veya Hareketi Azalt açıksa atlanır.
- Not: Linux/Windows kare tepsi simgesinde çalışma maskotu ~%7 küçüldü, uyku maskotu büyüdü (Faz 7'de ele alınır).

## Faz 4 — macOS panel alt kısmı: "Oturumlar" bölümü ✅
Referans: Claude Status Bar menüsü: "Sessions" başlığı, satırda ok + proje · dal + "CLI" etiketi.
Prompt metni yok; açık oturumlar (çalışan + son 10 dk boşta).
- [x] Çekirdek: `activity` oturumlarına `branch` ve `client` (Claude `gitBranch`/`entrypoint`), `docs/API.md`.
- [x] Swift `LiveSession`: `branch`, `client` opsiyonel (init varsayılanları, `EventTests`).
- [x] `PanelFooter.swift` `SessionsSection` (eski `LiveRow` kalktı): çalışanlar önce, en çok 6 satır; satır:
      açılır ok, durum noktası (çalışırken aqua + nabız halkası), proje · dal, istemci rozeti (cli→CLI,
      *vscode*→VS Code, boşsa araç adı), süre (çalışırken tur süresi, boştaysa "4dk boşta"); açılınca
      araç, başlangıç, son etkinlik.
- [x] Kodlama animasyonu Kutluhan'ın "yukarıda, tıklayınca, AI çalışırken" tarifine göre panelin
      **başlığında** (`PanelHeader.swift` `CodingPill`): iki satırlık mini editör uydurma kodu harf harf
      yazar, imleç yanıp söner; boştayken ay + "Boşta". (Orijinal "Pasted text #6" hiç ulaşmadı.)

## Faz 5 — Renk: GTA VI / Vice City ✅
- [x] `Theme.swift`: zemin erik → mor gece → gece laciverti; vurgu neon pembe, canlı = havuz aqua,
      logo gradyanı pembe→turuncu→lila (`Theme.brand`); araç renkleri neon tonlara çekildi.
- [x] `CardStyle`: kart başı gradyan (özet gün batımı, token nane, süre mercan, grafik okyanus,
      araçlar alacakaranlık lila, oturumlar gece, kotalar mercan, projeler nane).
- [x] `ShareCard` (Görsel olarak kopyala) aynı dil; Ayarlar penceresi temayı otomatik aldı.

## Faz 6 — "glow-widgets" kalitesinde animasyonlu panel ✅
- [x] `GlowCard` (Components.swift): kart gradyanı + köşe ışığı, `onContinuousHover` ile ±3° 3B eğilme,
      imleci izleyen radyal parlama, 1.012 büyüme; giriş bulanıklık + ölçek + kayma, sırayla (Reveal).
- [x] Özet kartı (`PanelCards.swift`): bütçe varsa golden-hour yayı, harcandıkça yükselen beyaz güneş,
      sarı→turuncu→pembe iz, nefes alan parlama; sayı sayarak gelir.
- [x] Token kartı: sayarak gelen sayı + kendini çizen çizgi; süre kartı: araç payı ışıklı çubuk.
- [x] Harcama grafiği: çubukların üstünde kendini çizen aqua trend çizgisi (aşımsız eğri).
- [x] Panel açılışı: üstten pembe-aqua ışık süpürmesi; Hareketi Azalt açıkken tüm hareketler durur.
- [x] Doğrulama: `PanelSnapshotTests` (yalnız `BURNRATE_SNAPSHOT_DIR` ile) paneli ekran dışında gerçek
      animasyonlarıyla çalıştırıp PNG'ye çizer (boşta/çalışırken, paylaşım kartı, Ayarlar).
- Not: hover eğilmesi anlık görüntüde görülemiyor; gerçek uygulamada göz kontrolü gerekli.

## Faz 7 — Linux ve Windows tasarımı ✅
macOS paneli (Faz 4–6) iki platforma taşındı; Kutluhan "tüm fazları bitir" dedi (2026-12-08).
- **Ortak:** Vice City paleti ve neon araç renkleri, kart başına gradyan (sunset, ocean, dusk, night, coral, mint), Burnrate yazısı ve AI çalışırken kod yazan hap (boştayken ay ve "Boşta"), bütçe yayı ve güneş, Token (kendini çizen çizgi) ve süre (araç payları) kartları, grafikte aqua trend çizgisi, dal / istemci / açılır ayrıntılı Oturumlar kartı, açılışta pembe-aqua ışık süpürmesi, azaltılmış harekete saygı.
- **Windows (`windows/frontend`):** kartlar imleçle 3D eğilir ve altında parlama gezer; bulanıklıktan sırayla gelir. `core.go` oturumda `branch` / `client` taşır (testli). Site turu aynı dosyalardan eşitlenir; turun sahte verisine dal, istemci ve bekleyen oturum eklendi.
- **Linux (`linux/burnrate/ui`):** yeni `cards.py`; GTK 3D dönüşüm yapamadığından eğilme yerine yalnız imleç parlaması. `LiveSession` dal / istemci taşır. GTK testleri Ubuntu konteynerinde 26/26; eskimiş tepsi testleri güncellendi, `argb_bytes` 255 taşması düzeltildi.
- Açık: kare tepsi simgesinde maskot boyu (Faz 3 notu) Linux/Windows'ta gerçek masaüstünde göz testi istiyor.

## Faz 8 — Denetim düzeltmeleri ve sürüm hazırlığı ✅ (2026-12-08)
- [x] Panel zemini opak (buzlu cam kalktı); Windows/Linux zemini aynı degrade.
- [x] Codex: hiç istem gönderilmemiş oturum aktif süre / oturum saymaz.
- [x] Antigravity: alt ajan deposu, `trajectory_metadata_blob` alan 6'daki kök konuşmaya bağlanır (oturum
      ve canlı satır); kayıt anahtarı depo başına kalır. Çalışma alanı (alan 7) projeye yazılır.
- [x] Proje adı: ev klasörünün kendisi `~` (kullanıcı adı proje gibi görünmesin).
- [x] Ay sonu tahmini: çekirdek `periods.month.forecast` (3. günden itibaren), 3 platform + site turu.
- [x] Defter sürümü 3: ilk açılışta geçmiş bir kez kayıtlardan yeniden kurulur.
- [x] CI: Windows `-race` + arm64 derlemesi, site Playwright E2E.
- [x] Sürüm 0.5.0: `project.yml`, Linux, site, metainfo, Dockerfile, `PKGBUILD`; paketler `dist/release-0.5.0/`.
- Bilerek yapılmadı: Projeler kartı varsayılan kapalı kaldı; Claude Code çoğunlukla ev klasöründen
  açıldığından liste şimdilik büyük ölçüde `~`.
- [x] Yayın (8 Aralık 2026): `v0.5.0` etiketi + GitHub sürümü, `PKGBUILD` sha256, site deploy,
  eski `usageai-site` sunucu öğeleri silindi, `release-macos.sh` artık temiz derliyor (imza mührü).

## Faz 9 — Kartlar camsı değil, ışıklı renk (2026-12-09)
- [x] Kart yüzeyi glow-widgets gibi: opak renk sol üstten ışır, kenara doğru koyulaşır; üstteki süt beyazı
      bant, beyaz parlak kenar ve köşedeki pastel hale kalktı (macOS, Windows, Linux, site turu).
- [x] Araçlar satırında uzun ad ("Antigravity") artık iki satıra bölünmüyor.
- [x] Oturum başladığı projede kalır: oturum ortasındaki `cd` projeyi değiştirmez (defter sürümü 4).
