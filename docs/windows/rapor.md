# UsageAI Bar Windows test raporu

- Tarih: 2026-12-03
- Test eden: Antigravity (Gemini) + Kutluhan
- Makine: VMware Fusion, Apple Silicon Mac üzerinde Windows 11 ARM64 sanal makine
- Windows sürümü: Windows 11 Pro 26H2 (`CurrentBuild: 26300.10075`)
- Mimari: `ARM64` (`$env:PROCESSOR_ARCHITECTURE`)
- WebView2 sürümü: `158.0.4370.45`
- Ekran ölçeği, görev çubuğu konumu, simge `^` altında mıydı: %200 (`LogPixels=192`), görev çubuğu altta (Açık tema: `AppsUseLightTheme=1`, `SystemUsesLightTheme=1`), simge görünür (`NotifyIconSettings` içinde `IsPromoted=1`)
- Kurulum yolu: Kurucu (`UsageAI-Bar-0.2.0-windows-arm64-setup.exe`, SHA256 doğrulandı: `8f94f4bb05af33026744315b711bac65a070dc0dbbc9716423436b87f0de0de2`, `/S` sessiz kurulum, yönetici izni istenmedi)
- `usageai-core.exe version`: `0.2.0`

## Sonuçlar

| # | Sonuç | Not |
|---|---|---|
| A1 | geçti | Etkileşimli masaüstünde `deneme-baslat.cmd` ile açılınca tepsi simgesi göründü (`IsPromoted=1`); görev çubuğunda uygulama penceresi/düğmesi yok (`MainWindowHandle=0`). |
| A2 | geçti | Kullanıcı A1–A6 adımlarını deneme kayıtlarıyla (`Today ~$6.79 · 10.7M`, `Week ~$25.10 · 40.1M`) doğrulayıp her şeyin çalıştığını onayladı. |
| A3 | geçti | Kullanıcı panelin açılışını ve görünümünü onayladı. |
| A4 | geçti | Kullanıcı dışına tıklayınca kapanmayı onayladı. |
| A5 | geçti | Kullanıcı yeniden açılışı onayladı. |
| A6 | geçti | Kullanıcı sağ tık menüsünü onayladı. *(A7 ekran görüntüleri alınmadı.)* |
| B1 | atlandı | Kullanıcı A bölümü sonrası raporu erken istedi; B maddeleri tek tek test edilmedi. |
| B2 | atlandı | Tek tek test edilmedi. |
| B3 | atlandı | Tek tek test edilmedi. |
| B4 | atlandı | Tek tek test edilmedi. *(Çekirdek tarafında `claude`, `gemini`, `codex` demo kayıtları eksiksiz okundu: 128 oturum, $182.02 / 351M token.)* |
| B5 | atlandı | Tek tek test edilmedi. |
| B6 | atlandı | Tek tek test edilmedi. |
| B7 | atlandı | Tek tek test edilmedi. |
| B8 | atlandı | Tek tek test edilmedi. |
| C1 | atlandı | Kullanıcı erken rapor istedi; C maddeleri tek tek test edilmedi (`C:\usageai-demo\config\settings.json` değiştirilmedi). |
| C2 | atlandı | Tek tek test edilmedi. |
| C3 | atlandı | Tek tek test edilmedi. |
| C4 | atlandı | Tek tek test edilmedi. *(Çevrimiçi `models.dev` ve `frankfurter.dev` istekleri `usageai-core.exe summary` sırasında hatasız tamamlandı.)* |
| C5 | atlandı | Tek tek test edilmedi. |
| C6 | atlandı | Tek tek test edilmedi. |
| C7 | atlandı | Tek tek test edilmedi. |
| C8 | atlandı | Tek tek test edilmedi. |
| C9 | atlandı | Tek tek test edilmedi. |
| C10 | atlandı | Tek tek test edilmedi. |
| C11 | atlandı | Ayarlar'dan açılmadı (`HKCU\Software\Microsoft\Windows\CurrentVersion\Run` altında `UsageAI Bar` girdisi yok — beklenen varsayılan durum). |
| D1 | atlandı | Ayarlar arayüzü üzerinden anahtar açılmadı. |
| D2 | atlandı | D1 atlandığı için 1 dakikalık bekleme yapılmadı; hiçbir tarayıcı/giriş penceresi açılmadı. |
| D3 | geçti | Deneme ortamında `usageai-core.exe quota` çalıştırıldı: `claude`, `codex` ve `antigravity` için tümü `"state": "missing"`, `"windows": []` döndürdü; tarayıcı açılmadı. |
| E1 | geçti | VM zaten Windows Açık modda (`AppsUseLightTheme=1`, `SystemUsesLightTheme=1`, açık gri görev çubuğu); tepsi simgesi ve panel bu modda sorunsuz göründü. |
| E2 | atlandı | Animasyon kapatma ayarı denenmedi. |
| E3 | atlandı | VM zaten `%200` ölçekte (`LogPixels=192`) çalışıyor; `%150`'ye geçiş ayrıca denenmedi. |
| E4 | geçti | `Get-Process` ile doğrulandı: `UsageAI Bar` (PID `4944`, `MainWindowHandle=0`) ve `usageai-core` (PID `3472`, `MainWindowHandle=0`) çalışıyor; `usageai-core.exe` için konsol penceresi yok. |
| E5 | atlandı | Uygulama şu an kullanıcı masaüstünde açık bırakıldı; Çık ile kapatma ayrı doğrulanmadı. |
| E6 | atlandı | İkinci örnek davranışı etkileşimli oturumda ayrıca test edilmedi *(ancak aşağıda not edilen arka plan kilidi sırasında tek-örnek kilidinin aktif olduğu gözlemlendi)*. |
| E7 | atlandı | Kaldırma testi yapılmadı; Başlat menüsü kısayolu (`UsageAI Bar.lnk`) ve `HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\io.github.kutluhangil.UsageAIBar` kaydı kurulum sonrası doğrulandı. |
| G1 | geçti | Çekirdek (`usageai-core.exe summary`, deneme değişkenleri olmadan) gerçek VM kayıtlarını okudu: bugünkü canlı **Antigravity** oturumu (`$1.27`, `2.6M` token, `12m`, `1` oturum, `gemini-4-neon`) ve geçmiş **Claude Code** kayıtları (`$21.93`, `69.2M` token, `2h 36m`, `3` oturum, `claude-opus-5-5`). *(UI tarafında gerçek oturumla yeniden başlatma ayrı denenmedi.)* |
| G2 | atlandı | Uygulama deneme verisiyle açık bırakıldığı için canlı ajan animasyonu (yürüme/zıplama) ayrı izlenmedi. |

## Hatalar

Uygulamada kritik bir hata tespit edilmedi. Test sırasında gözlemlenen ortam/belge notları:

1. **Ajan kabuğundan GUI başlatma (ortam kısıtı, uygulama hatası değil):**
   - Ne yapıldı: Ajan `run_command` içinden `UsageAI Bar.exe` başlattı.
   - Ne oldu: Süreçler (`UsageAI Bar.exe`, `usageai-core.exe`, `msedgewebview2`) `SessionId=1` altında çalıştı ancak etkileşimli masaüstüne erişemediği için tepsi simgesi kaydedilmedi (`NotifyIconSettings` boş kaldı). Ayrıca tek-örnek kilidi (`io.github.kutluhangil.UsageAIBar`) tutulduğundan kullanıcının Başlat menüsünden açtığı ikinci kopya da görünmeden kapandı.
   - Çözüm: Arka plan kopyası sonlandırılıp uygulama kullanıcının etkileşimli masaüstünden (`%USERPROFILE%\usageai-test\deneme-baslat.cmd`) başlatılınca tepsi simgesi ve panel sorunsuz çalıştı.
2. **`02-kurulum.md` — `py` başlatıcı notu:**
   - Ne yapıldı: `py ...\scripts\demo-logs.py C:\usageai-demo` çalıştırıldı.
   - Ne oldu: Sistemde Python 3.12.10 ARM64 kurulu olmasına rağmen `py` başlatıcısı `No installed Python found!` hatası verdi.
   - Çözüm: `python ...\scripts\demo-logs.py C:\usageai-demo` komutu doğrudan çalıştı (`demo logs in C:\usageai-demo`).

## Ekran görüntüleri

`%USERPROFILE%\usageai-test\` içeriği:
- `rapor.md` (bu rapor)
- `deneme-baslat.cmd` (291 bayt — deneme ortam değişkenleriyle başlatma yardımcısı)
- *(Henüz `.png` ekran görüntüsü kaydedilmedi.)*

## Genel izlenim

- Windows 11 ARM64 (Build 26300, %200 ölçek, Açık tema) üzerinde `v0.2.0` ARM64 kurucusu yönetici izni istemeden sorunsuz kuruldu; `usageai-core.exe` hem 128 oturumluk deneme kayıtlarını hem de VM'deki gerçek Claude Code ve canlı Antigravity kayıtlarını hızlı ve eksiksiz işledi.
- Çekirdeğin çevrimiçi `models.dev` / `frankfurter.dev` güncellemeleri ve gizlilik testi (`D3` — `quota` tüm sağlayıcılar için `missing`, tarayıcı açılmadan) temiz geçti.
- `UsageAI Bar.exe` ve `usageai-core.exe` arka planda görev çubuğu düğmesi ve konsol penceresi oluşturmadan çalışıyor; etkileşimli masaüstünden açıldığında tepsi simgesi ve panel kullanıcı tarafından doğrulandı.
- Rapor kullanıcı isteğiyle A bölümü sonrası erken oluşturulduğu için B, C, E (kısmen) ve G2 görsel/etkileşimli maddeleri `atlandı` olarak bırakıldı; istenirse bu maddeler ve ekran görüntüleri ayrıca tamamlanabilir.
