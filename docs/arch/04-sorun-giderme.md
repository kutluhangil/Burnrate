# 04 · Sorun giderme (Arch)

Önce uygulamayı terminalden aç; hatalar orada görünür:

```bash
mkdir -p ~/usageai-test && usageai-bar 2>&1 | tee ~/usageai-test/uygulama.log
```

| Belirti | Neden / çözüm |
|---|---|
| Tepsi simgesi yok (KDE) | Tepsideki `^` ok → Yapılandır → Girdiler → UsageAI Bar → "Her zaman göster". |
| Tepsi simgesi yok (GNOME) | `sudo pacman -S gnome-shell-extension-appindicator && gnome-extensions enable appindicatorsupport@rgcjonas.gmail.com`, oturumu kapatıp aç. |
| `makepkg`: `go: command not found` | `sudo pacman -S go` |
| `makepkg`: `One or more files did not pass the validity check!` | İndirilen arşiv bozuk ya da GitHub arşivi değişmiş. `rm -f ~/usageai-pkg/*.tar.gz` ile yeniden dene; yine olursa B yolunu kullan ve raporda belirt. |
| `makepkg`: `check()` içinde `FAIL` | Hatalı test çıktısını olduğu gibi rapora koy (en önemli bulgu budur). Kurmak için geçici olarak `makepkg -si --nocheck`. |
| `ModuleNotFoundError: gi` | `sudo pacman -S python-gobject python-cairo` |
| `Namespace Adw not available` | `sudo pacman -S libadwaita` |
| Pencere "usageai-core bulunamadı" der | `ls -l /usr/lib/usageai-bar/usageai-core`. Yoksa paketi yeniden kur. |
| Pencere "Kayıtların okunuyor…"da kalıyor | `usageai-core summary` çalıştır. Kayıt yoksa sıfır döner; deneme kayıtlarını kullan (02). |
| Bildirim gelmiyor | Masaüstünün bildirim ayarlarında UsageAI Bar açık mı, "Rahatsız etme" kapalı mı. |
| Ses yok | `sudo pacman -S libcanberra` (`canberra-gtk-play` gerekir). |
| Arch Linux ARM'da ekran siyah | Fusion'da 3D hızlandırmayı kapat; olmazsa önyükleyici satırına `nomodeset` ekle. |

Ayarları sıfırlamak: `rm -rf ~/.config/usageai-bar`. Defteri sıfırlamak (kayıtlardan yeniden
okunur): `rm -rf ~/.local/share/usageai-bar`.
