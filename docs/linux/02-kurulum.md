# 02 · Kurulum (Ubuntu)

## 1. Paketi indir ve kur

```bash
# [VM]
V=0.2.0
ARCH=$(dpkg --print-architecture)        # Apple Silicon VM'de arm64, Intel'de amd64
cd ~/Downloads
curl -fLO https://github.com/kutluhangil/UsageAI-Bar/releases/download/v$V/usageai-bar_${V}_${ARCH}.deb
curl -fLO https://github.com/kutluhangil/UsageAI-Bar/releases/download/v$V/SHA256SUMS
grep "usageai-bar_${V}_${ARCH}.deb" SHA256SUMS | sha256sum -c -     # "OK" yazmalı
sudo apt install -y ./usageai-bar_${V}_${ARCH}.deb
```

`apt` eksik bağımlılıkları (GTK 4, libadwaita, Python GObject) kendisi kurar.

## 2. Doğrula

```bash
# [VM]
usageai-core version          # 0.2.0
usageai-core summary          # bugün, hafta, ay... tablosu (kayıt yoksa sıfırlar)
ls /usr/share/applications/io.github.kutluhangil.UsageAIBar.desktop
```

Sonra uygulamayı aç: **Etkinlikler → "UsageAI Bar"** ya da terminalde `setsid -f usageai-bar >/dev/null 2>&1` (terminal kapansa da açık kalır).
Üst çubuğun sağında robot simgesi belirmeli (README'deki "Uygulama nerede durur?").

## 3. Deneme kayıtları (gerçek AI aracı yoksa)

VM'de Claude Code / Codex yoksa panel boş görünür. Uydurma kayıtlar üret ve uygulamayı onlarla
aç. Gerçek ev klasörüne dokunmaz.

```bash
# [VM] depo (deneme betiği için)
sudo apt install -y git python3
git clone https://github.com/kutluhangil/UsageAI-Bar.git ~/UsageAI-Bar
python3 ~/UsageAI-Bar/scripts/demo-logs.py ~/usageai-demo

# Açık uygulamayı kapat (tepsi simgesi → sağ tık → Çık), sonra:
HOME=~/usageai-demo CLAUDE_CONFIG_DIR=~/usageai-demo/.claude CODEX_HOME=~/usageai-demo/.codex \
  XDG_CONFIG_HOME=~/usageai-demo/.config XDG_DATA_HOME=~/usageai-demo/.local/share \
  setsid -f usageai-bar >/dev/null 2>&1
```

Uygulama tek örnek çalışır: açık bir kopya varsa yeni komut yalnız onu öne getirir, bu yüzden önce **Çık**.

## Paket yoksa: depodan derleme (yedek yol)

İndirme tutmazsa ya da Kutluhan bir düzeltmeyi denemeni isterse:

```bash
# [VM] 26.04'te depodaki Go yeter; 24.04'te: sudo snap install go --classic
sudo apt install -y git golang-go dpkg-dev python3-gi python3-gi-cairo gir1.2-gtk-4.0 gir1.2-adw-1
cd ~/UsageAI-Bar && git pull
(cd core && CGO_ENABLED=0 go build -trimpath -o bin/usageai-core ./cmd/usageai-core)
linux/packaging/build-deb.sh 0.2.0 "$(dpkg --print-architecture)" core/bin/usageai-core dist
sudo apt install -y ./dist/usageai-bar_0.2.0_*.deb
```

## Kaldırma

```bash
# [VM]
sudo apt remove -y usageai-bar
rm -rf ~/.config/usageai-bar ~/.local/share/usageai-bar ~/.cache/usageai-bar ~/.local/state/usageai-bar
```

Sonraki adım: [03-test-listesi.md](03-test-listesi.md).
