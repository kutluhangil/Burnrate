# 02 · Kurulum (Arch)

## A. Yayımlanmış sürüm (önce bunu dene)

`PKGBUILD`, etiketli `v0.5.0` kaynağını GitHub'dan indirir, sha256 ile doğrular, çekirdeği derler,
Go testlerini çalıştırır (`check()`) ve paketi kurar.

```bash
sudo pacman -S --needed base-devel go
mkdir -p ~/burnrate-pkg && cp ~/Burnrate/linux/packaging/arch/PKGBUILD ~/burnrate-pkg/
cd ~/burnrate-pkg && makepkg -si
```

Bağımlılıklar (`gtk4`, `libadwaita`, `python-gobject`, `python-cairo`) kendiliğinden kurulur.
Test satırlarının hepsi `ok` olmalı; çıktıyı rapora özetle.

## B. Fork'undaki sürüm (bir düzeltmeyi denerken)

Kaynağı yerel kopyadan hazırlar, indirme yapmaz:

```bash
cd ~/Burnrate && git pull
V=$(sed -n 's/^pkgver=//p' linux/packaging/arch/PKGBUILD)
rm -rf ~/burnrate-pkg-dev && mkdir -p ~/burnrate-pkg-dev && cp linux/packaging/arch/PKGBUILD ~/burnrate-pkg-dev/
git archive --prefix="Burnrate-$V/" -o ~/burnrate-pkg-dev/burnrate-$V.tar.gz HEAD
cd ~/burnrate-pkg-dev && makepkg -si --skipchecksums
```

(`--skipchecksums` burada doğru: arşiv yerel, sha256 yayımlanmış sürüme ait.)

## Doğrula

```bash
burnrate-core version          # 0.5.0
burnrate-core summary          # bugün, hafta, ay... tablosu (kayıt yoksa sıfırlar)
pacman -Qi burnrate | head -3
```

Uygulamayı aç: uygulama menüsünden **Burnrate** ya da terminalde `setsid -f burnrate >/dev/null 2>&1` (terminal kapansa da açık kalır).
Tepside robot simgesi belirmeli.

## Deneme kayıtları (AI aracın yoksa ya da kendi verini göstermek istemiyorsan)

```bash
python3 ~/Burnrate/scripts/demo-logs.py ~/burnrate-demo
# Açık uygulamayı kapat (tepsi simgesi → sağ tık → Çık), sonra:
DEMO="$HOME/burnrate-demo"
HOME="$DEMO" CLAUDE_CONFIG_DIR="$DEMO/.claude" CODEX_HOME="$DEMO/.codex" \
  XDG_CONFIG_HOME="$DEMO/.config" XDG_DATA_HOME="$DEMO/.local/share" \
  setsid -f burnrate >/dev/null 2>&1
```

Uygulama tek örnek çalışır: açık bir kopya varsa yeni komut yalnız onu öne getirir, önce **Çık**.

## Kaldırma

```bash
sudo pacman -R burnrate
rm -rf ~/.config/burnrate ~/.local/share/burnrate ~/.cache/burnrate ~/.local/state/burnrate
```

Sonraki adım: [03-test-listesi.md](03-test-listesi.md).
