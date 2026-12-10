# 02 · Kurulum (Ubuntu)

## 1. Paketi indir ve kur

```bash
# [VM]
V=0.6.0
ARCH=$(dpkg --print-architecture)        # Apple Silicon VM'de arm64, Intel'de amd64
cd ~/Downloads
curl -fLO https://github.com/kutluhangil/Burnrate/releases/download/v$V/burnrate_${V}_${ARCH}.deb
curl -fLO https://github.com/kutluhangil/Burnrate/releases/download/v$V/SHA256SUMS
grep "burnrate_${V}_${ARCH}.deb" SHA256SUMS | sha256sum -c -     # "OK" yazmalı
sudo apt install -y ./burnrate_${V}_${ARCH}.deb
```

`apt` eksik bağımlılıkları (GTK 4, libadwaita, Python GObject) kendisi kurar.

## 2. Doğrula

```bash
# [VM]
burnrate-core version          # 0.6.0
burnrate-core summary          # bugün, hafta, ay... tablosu (kayıt yoksa sıfırlar)
ls /usr/share/applications/io.github.kutluhangil.Burnrate.desktop
```

Sonra uygulamayı aç: **Etkinlikler → "Burnrate"** ya da terminalde `setsid -f burnrate >/dev/null 2>&1` (terminal kapansa da açık kalır).
Üst çubuğun sağında Claude karakteri belirmeli (README'deki "Uygulama nerede durur?").

## 3. Deneme kayıtları (gerçek AI aracı yoksa)

VM'de Claude Code / Codex yoksa panel boş görünür. Uydurma kayıtlar üret ve uygulamayı onlarla
aç. Gerçek ev klasörüne dokunmaz.

```bash
# [VM] depo (deneme betiği için)
sudo apt install -y git python3
git clone https://github.com/kutluhangil/Burnrate.git ~/Burnrate
python3 ~/Burnrate/scripts/demo-logs.py ~/burnrate-demo

# Açık uygulamayı kapat (tepsi simgesi → sağ tık → Çık), sonra:
DEMO="$HOME/burnrate-demo"
HOME="$DEMO" CLAUDE_CONFIG_DIR="$DEMO/.claude" CODEX_HOME="$DEMO/.codex" \
  XDG_CONFIG_HOME="$DEMO/.config" XDG_DATA_HOME="$DEMO/.local/share" \
  setsid -f burnrate >/dev/null 2>&1
```

Uygulama tek örnek çalışır: açık bir kopya varsa yeni komut yalnız onu öne getirir, bu yüzden önce **Çık**.

## Paket yoksa: depodan derleme (yedek yol)

İndirme tutmazsa ya da Kutluhan bir düzeltmeyi denemeni isterse:

```bash
# [VM] 26.04'te depodaki Go yeter; 24.04'te: sudo snap install go --classic
sudo apt install -y git golang-go dpkg-dev python3-gi python3-gi-cairo gir1.2-gtk-4.0 gir1.2-adw-1
cd ~/Burnrate && git pull
(cd core && CGO_ENABLED=0 go build -trimpath -o bin/burnrate-core ./cmd/burnrate-core)
linux/packaging/build-deb.sh 0.6.0 "$(dpkg --print-architecture)" core/bin/burnrate-core dist
sudo apt install -y ./dist/burnrate_0.6.0_*.deb
```

## Kaldırma

```bash
# [VM]
sudo apt remove -y burnrate
rm -rf ~/.config/burnrate ~/.local/share/burnrate ~/.cache/burnrate ~/.local/state/burnrate
```

Sonraki adım: [03-test-listesi.md](03-test-listesi.md).
