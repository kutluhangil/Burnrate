# 04 · Sorun giderme

| Belirti | Neden / çözüm |
|---|---|
| SmartScreen "Windows bilgisayarınızı korudu" | Dosya imzalı değil. **Ek bilgi → Yine de çalıştır**. Zip için `Unblock-File` (02). |
| Kurulum "dosya kullanımda" der | Uygulama açık. Tepsi → **Çık**, ya da `Stop-Process -Name "Burnrate","burnrate-core" -Force`, sonra yeniden kur. |
| Tepsi simgesi yok | `^` okunun altındaki gizli simgelere bak. Ayarlar → Kişiselleştirme → Görev çubuğu → **Diğer sistem tepsisi simgeleri** → Burnrate'i aç. |
| Panel boş ya da beyaz | WebView2 eksik/bozuk. <https://developer.microsoft.com/microsoft-edge/webview2/> → **Evergreen Bootstrapper** indir, kur, uygulamayı yeniden aç. |
| Panelde "burnrate-core bulunamadı" | `burnrate-core.exe` uygulamanın yanında olmalı (`dir "$env:LOCALAPPDATA\Programs\Burnrate"`). Yoksa yeniden kur. |
| `burnrate-core.exe` "bu uygulama bilgisayarınızda çalışmaz" | Yanlış mimari: ARM'a amd64 ya da tersi. `$env:PROCESSOR_ARCHITECTURE` ile doğru dosyayı kur. (ARM64 Windows amd64'ü öykünerek çalıştırabilir; yine de doğru dosyayı kullan.) |
| Panel "Kayıtların okunuyor…"da kalıyor | `burnrate-core.exe summary` çalıştır. Kayıt yoksa sıfır döner: deneme kayıtlarını kullan (02). Hata yazıyorsa rapora ekle. |
| Bildirim gelmiyor | Ayarlar → Sistem → Bildirimler: açık mı, "Rahatsız etme" kapalı mı, listede Burnrate açık mı. |
| Ses yok | Ayarlar'da Ses "Kapalı" mı; Windows ses düzeyi; deneme kayıtları "tur bitti" olayı üretmez, gerçek bir araç gerekir (atla). |
| Panel yanlış yerde açılıyor | Görev çubuğu üstte/yanda ise beklenen konum değişir; konumu ve ekran görüntüsünü rapora yaz. |

Günlük: uygulama dosyaya günlük yazmaz. Komut satırından açınca hata çıktısı görünmez (GUI uygulaması).
Çekirdeği elle çalıştırıp çıktısına bakmak için:

```powershell
# [VM] 10 saniye izle, Ctrl+C ile dur
& "$env:LOCALAPPDATA\Programs\Burnrate\burnrate-core.exe" watch --offline
```

Ayarları sıfırlamak: `Remove-Item -Recurse "$env:APPDATA\Burnrate"`. Defteri sıfırlamak
(kayıtlardan yeniden okunur): `Remove-Item -Recurse "$env:LOCALAPPDATA\Burnrate"`.
