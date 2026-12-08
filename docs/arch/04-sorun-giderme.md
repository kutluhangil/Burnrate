# 04 · Sorun giderme (Arch)

Önce uygulamayı terminalden aç; hatalar orada görünür:

```bash
mkdir -p ~/burnrate-test && burnrate 2>&1 | tee ~/burnrate-test/uygulama.log
```

| Belirti | Neden / çözüm |
|---|---|
| Tepsi simgesi yok (KDE) | Tepsideki `^` ok → Yapılandır → Girdiler → Burnrate → "Her zaman göster". |
| Tepsi simgesi yok (GNOME) | `sudo pacman -S gnome-shell-extension-appindicator && gnome-extensions enable appindicatorsupport@rgcjonas.gmail.com`, oturumu kapatıp aç. |
| `makepkg`: `go: command not found` | `sudo pacman -S go` |
| `makepkg`: `One or more files did not pass the validity check!` | İndirilen arşiv bozuk ya da GitHub arşivi değişmiş. `rm -f ~/burnrate-pkg/*.tar.gz` ile yeniden dene; yine olursa B yolunu kullan ve raporda belirt. |
| `makepkg`: `check()` içinde `FAIL` | Hatalı test çıktısını olduğu gibi rapora koy (en önemli bulgu budur). Kurmak için geçici olarak `makepkg -si --nocheck`. |
| `ModuleNotFoundError: gi` | `sudo pacman -S python-gobject python-cairo` |
| `Namespace Adw not available` | `sudo pacman -S libadwaita` |
| Pencere "burnrate-core bulunamadı" der | `ls -l /usr/lib/burnrate/burnrate-core`. Yoksa paketi yeniden kur. |
| Pencere "Kayıtların okunuyor…"da kalıyor | `burnrate-core summary` çalıştır. Kayıt yoksa sıfır döner; deneme kayıtlarını kullan (02). |
| Bildirim gelmiyor | Masaüstünün bildirim ayarlarında Burnrate açık mı, "Rahatsız etme" kapalı mı. |
| Ses yok | `sudo pacman -S libcanberra` (`canberra-gtk-play` gerekir). |
| Arch Linux ARM'da ekran siyah | Fusion'da 3D hızlandırmayı kapat; olmazsa önyükleyici satırına `nomodeset` ekle. |

Ayarları sıfırlamak: `rm -rf ~/.config/burnrate`. Defteri sıfırlamak (kayıtlardan yeniden
okunur): `rm -rf ~/.local/share/burnrate`.
