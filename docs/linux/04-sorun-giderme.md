# 04 · Sorun giderme (Ubuntu)

Önce uygulamayı terminalden aç; hatalar orada görünür:

```bash
mkdir -p ~/usageai-test && usageai-bar 2>&1 | tee ~/usageai-test/uygulama.log
```

| Belirti | Neden / çözüm |
|---|---|
| Tepsi simgesi yok | AppIndicator eklentisi kapalı: `sudo apt install -y gnome-shell-extension-appindicator && gnome-extensions enable ubuntu-appindicators@ubuntu.com`, sonra oturumu kapatıp aç. |
| `ModuleNotFoundError: gi` | `sudo apt install python3-gi python3-gi-cairo` |
| `Namespace Adw not available` | `sudo apt install gir1.2-adw-1` |
| Pencere "usageai-core bulunamadı" der | `ls -l /usr/lib/usageai-bar/usageai-core`. Yoksa paket eksik kurulmuş, yeniden kur. Elle denemek için `USAGEAI_CORE=/yol/usageai-core usageai-bar`. |
| `usageai-core: cannot execute binary file` | Yanlış mimari: ARM VM'e amd64 paketi kurulmuş. `uname -m` ile kontrol et, doğru paketi kur. |
| Pencere boş, "Kayıtların okunuyor…"da kalıyor | `usageai-core summary` çalıştır. Kayıt yoksa sıfır döner; deneme kayıtlarını kullan (02). |
| Bildirim gelmiyor | GNOME Ayarlar → Bildirimler → UsageAI Bar açık mı. "Rahatsız etme" kapalı mı. |
| Ses yok | `canberra-gtk-play` gerekir: `sudo apt install gnome-session-canberra`. |
| `curl`: 404 | Sürüm adı yanlış yazılmış ya da mimari boş: `echo $V $ARCH`. |
| VM'de ekran siyah ya da çok yavaş | Fusion → Ayarlar → Ekran → 3D hızlandırmayı aç/kapat dene. |
| `apt`: bağımlılık hatası (24.04 öncesi) | GTK 4.12+ ve libadwaita 1.5+ gerekir; Ubuntu 24.04 ya da daha yenisi kullan. |

Ayarları sıfırlamak: `rm -rf ~/.config/usageai-bar`. Defteri sıfırlamak (kayıtlardan yeniden
okunur): `rm -rf ~/.local/share/usageai-bar`.
