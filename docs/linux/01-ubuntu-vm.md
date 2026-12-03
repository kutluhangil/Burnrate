# 01 · Ubuntu 26.04 LTS sanal makinesi (VMware Fusion, ARM64)

Beyindeki karar Ubuntu için **26.04 LTS**. 24.04 LTS de desteklenir; adımlar aynıdır.

## 1. ISO

- [Mac] <https://ubuntu.com/download/desktop> adresinden **Ubuntu 26.04 LTS Desktop, ARM64**
  ISO'sunu indir (`ubuntu-26.04*-desktop-arm64.iso`). Apple Silicon'da `amd64` ISO açılmaz.
- Intel bilgisayarda aynı sayfadan `amd64` ISO alınır.

## 2. Sanal makine

[Mac] VMware Fusion:

1. **File → New…**, ISO'yu sürükle.
2. **Linux → Ubuntu 64-bit Arm** (Fusion sürümüne göre "Other Linux 6.x kernel 64-bit Arm").
3. Ayarlar: 4 çekirdek, 8 GB bellek, 40 GB disk. Ekran: **3D hızlandırma açık**.
4. Kurulumda **"Normal installation"** ve **"Install third-party software"** seç.
   Kullanıcı adı serbest.

[VM] Kurulumdan sonra bir kez:

```bash
sudo apt update && sudo apt full-upgrade -y
sudo apt install -y open-vm-tools-desktop git curl
sudo reboot
```

`open-vm-tools-desktop`, pano paylaşımı ve ekran boyutu için gerekir.

## 3. Hangi masaüstündeyim? (GNOME mi KDE mi)

[VM]

```bash
echo "$XDG_CURRENT_DESKTOP / $XDG_SESSION_TYPE"
```

| Çıktı | Anlamı |
|---|---|
| `ubuntu:GNOME / wayland` | Standart Ubuntu (GNOME). Bu belgede varsayılan budur. |
| `KDE / wayland` | Kubuntu (KDE Plasma) |
| `... / x11` | Eski X11 oturumu. Uygulama burada da çalışır. |

Ubuntu'nun kendi ISO'su her zaman GNOME'dur. KDE ile test etmek istersen ayrı bir VM'e Kubuntu
26.04 kur ya da bu VM'e `sudo apt install kubuntu-desktop` ekle; girişte oturum menüsünden
"Plasma" seç.

## 4. Tepsi simgesi için (yalnız GNOME)

GNOME tek başına tepsi simgesi göstermez. Ubuntu bunu **"Ubuntu AppIndicators"** eklentisiyle
çözer ve eklenti varsayılan olarak açıktır. Kontrol:

```bash
gnome-extensions list --enabled | grep -i appindicator
```

Bir satır çıkmalı (`ubuntu-appindicators@ubuntu.com`). Çıkmazsa:

```bash
sudo apt install -y gnome-shell-extension-appindicator
gnome-extensions enable ubuntu-appindicators@ubuntu.com
```

Sonra oturumu kapatıp aç. KDE'de ek bir şey gerekmez.

Sonraki adım: [03-kurulum.md](03-kurulum.md).
