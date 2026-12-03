# 03 · Kurulum

Önce sürüm yayımlanmış mı bak: <https://github.com/kutluhangil/UsageAI-Bar/releases>.
`v0.2.0` (ya da daha yenisi) varsa **A**, yoksa **B** (depodan derleme).

[VM] Mimari:

```bash
uname -m      # aarch64 → arm64 paketi; x86_64 → amd64 paketi
```

## Ubuntu / Debian

### A. Hazır paket

```bash
V=0.2.0
ARCH=$(dpkg --print-architecture)        # arm64 ya da amd64
cd ~/Downloads
curl -LO https://github.com/kutluhangil/UsageAI-Bar/releases/download/v$V/usageai-bar_${V}_${ARCH}.deb
sudo apt install -y ./usageai-bar_${V}_${ARCH}.deb
```

### B. Depodan derleme

Ubuntu 26.04'te Go 1.26 depoda var. 24.04'te depo sürümü eski, onun yerine
`sudo snap install go --classic` kullan.

```bash
sudo apt install -y git golang-go dpkg-dev python3-gi python3-gi-cairo gir1.2-gtk-4.0 gir1.2-adw-1
git clone https://github.com/kutluhangil/UsageAI-Bar.git ~/UsageAI-Bar
cd ~/UsageAI-Bar
(cd core && CGO_ENABLED=0 go build -trimpath -o bin/usageai-core ./cmd/usageai-core)
linux/packaging/build-deb.sh 0.2.0 "$(dpkg --print-architecture)" core/bin/usageai-core dist
sudo apt install -y ./dist/usageai-bar_0.2.0_*.deb
```

## Arch Linux / Arch Linux ARM

```bash
sudo pacman -S --needed --noconfirm base-devel git go
git clone https://github.com/kutluhangil/UsageAI-Bar.git ~/UsageAI-Bar
```

### A. Yayımlanmış sürüm

```bash
mkdir -p ~/usageai-pkg && cp ~/UsageAI-Bar/linux/packaging/arch/PKGBUILD ~/usageai-pkg/
cd ~/usageai-pkg && makepkg -si
```

### B. Yayımlanmamış (depodaki) sürüm

PKGBUILD normalde etiketli sürümü indirir. Etiket yoksa kaynağı yerel kopyadan hazırla:

```bash
cd ~/UsageAI-Bar
V=$(sed -n 's/^pkgver=//p' linux/packaging/arch/PKGBUILD)
mkdir -p ~/usageai-pkg && cp linux/packaging/arch/PKGBUILD ~/usageai-pkg/
git archive --prefix="UsageAI-Bar-$V/" -o ~/usageai-pkg/usageai-bar-$V.tar.gz HEAD
cd ~/usageai-pkg && makepkg -si --skipchecksums
```

`makepkg` Go testlerini de çalıştırır (`check()`); hepsi `ok` olmalı.

## Kurulumu doğrula (her dağıtımda)

```bash
usageai-core version          # 0.2.0
usageai-core summary          # bugün, hafta, ay... tablosu (kayıt yoksa sıfırlar)
ls /usr/share/applications/io.github.kutluhangil.UsageAIBar.desktop
```

## Gerçek AI aracı yoksa: deneme kayıtları

VM'de Claude Code / Codex kurulu değilse uygulama boş görünür. Uydurma kayıtlar üret ve
uygulamayı onlarla aç (gerçek ev klasörüne dokunmaz):

```bash
python3 ~/UsageAI-Bar/scripts/demo-logs.py ~/usageai-demo
HOME=~/usageai-demo CLAUDE_CONFIG_DIR=~/usageai-demo/.claude CODEX_HOME=~/usageai-demo/.codex \
  XDG_CONFIG_HOME=~/usageai-demo/.config XDG_DATA_HOME=~/usageai-demo/.local/share \
  usageai-bar
```

(A yoluyla kurduysan depoyu yine de klonla, betik oradadır.) Uygulama tek örnek çalışır:
önce açık olanı tepsi menüsünden **Çık** ile kapat, yoksa yeni komut yalnız eskisini öne getirir.

## Kaldırma

```bash
sudo apt remove usageai-bar      # Ubuntu
sudo pacman -R usageai-bar       # Arch
rm -rf ~/.config/usageai-bar ~/.local/share/usageai-bar ~/.cache/usageai-bar ~/.local/state/usageai-bar
```

Sonraki adım: [04-test-listesi.md](04-test-listesi.md).
