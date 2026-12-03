# 05 · Sorun giderme

Önce uygulamayı terminalden aç; hatalar orada görünür:

```bash
usageai-bar 2>&1 | tee ~/usageai-test/uygulama.log
```

| Belirti | Neden / çözüm |
|---|---|
| Tepsi simgesi yok (GNOME) | AppIndicator eklentisi kapalı. Ubuntu: `gnome-extensions enable ubuntu-appindicators@ubuntu.com`; Arch: `gnome-extensions enable appindicatorsupport@rgcjonas.gmail.com`. Oturumu kapatıp aç. |
| Tepsi simgesi yok (KDE) | Sistem tepsisi ayarlarında "UsageAI Bar" gizli olabilir: tepsideki ok → Yapılandır → Girdiler → Her zaman göster. |
| `ModuleNotFoundError: gi` | Ubuntu: `sudo apt install python3-gi python3-gi-cairo`; Arch: `sudo pacman -S python-gobject python-cairo`. |
| `Namespace Adw not available` | Ubuntu: `sudo apt install gir1.2-adw-1`; Arch: `sudo pacman -S libadwaita`. |
| Pencere "usageai-core bulunamadı" der | `ls -l /usr/lib/usageai-bar/usageai-core`. Yoksa paket eksik kurulmuş, yeniden kur. Elle denemek için `USAGEAI_CORE=/yol/usageai-core usageai-bar`. |
| `usageai-core: cannot execute binary file` | Yanlış mimari: ARM VM'e amd64 paketi kurulmuş. `uname -m` ile kontrol et, doğru paketi kur. |
| Pencere boş, "Kayıtların okunuyor…"da kalıyor | `usageai-core summary` çalıştır. Kayıt yoksa sıfır döner; deneme kayıtlarını kullan (03). |
| Bildirim gelmiyor | GNOME Ayarlar → Bildirimler → UsageAI Bar açık mı. "Rahatsız etme" kapalı mı. |
| Ses yok | `canberra-gtk-play` gerekir: Ubuntu `gnome-session-canberra`, Arch `libcanberra`. |
| Arch ARM'da ekran siyah | Fusion'da 3D hızlandırmayı kapatıp dene. Olmazsa önyükleyici satırına `nomodeset` ekleyip aç, raporda belirt. |
| `makepkg`: `go: command not found` | `sudo pacman -S go`. |
| `makepkg`: `ERROR: Failure while downloading` | Etiketli sürüm henüz yok: 03'teki "B. Yayımlanmamış sürüm" yolunu kullan. |
| `apt`: bağımlılık hatası (24.04 öncesi) | GTK 4.12+ ve libadwaita 1.5+ gerekir; Ubuntu 24.04 ya da daha yenisi kullan. |

Ayarları sıfırlamak: `rm -rf ~/.config/usageai-bar`. Defteri sıfırlamak (kayıtlardan yeniden
okunur): `rm -rf ~/.local/share/usageai-bar`.
