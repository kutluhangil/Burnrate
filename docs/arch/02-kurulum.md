# 02 · Kurulum (Arch)

## A. Yayımlanmış sürüm (önce bunu dene)

`PKGBUILD`, etiketli `v0.2.0` kaynağını GitHub'dan indirir, sha256 ile doğrular, çekirdeği derler,
Go testlerini çalıştırır (`check()`) ve paketi kurar.

```bash
sudo pacman -S --needed base-devel go
mkdir -p ~/usageai-pkg && cp ~/UsageAI-Bar/linux/packaging/arch/PKGBUILD ~/usageai-pkg/
cd ~/usageai-pkg && makepkg -si
```

Bağımlılıklar (`gtk4`, `libadwaita`, `python-gobject`, `python-cairo`) kendiliğinden kurulur.
Test satırlarının hepsi `ok` olmalı; çıktıyı rapora özetle.

## B. Fork'undaki sürüm (bir düzeltmeyi denerken)

Kaynağı yerel kopyadan hazırlar, indirme yapmaz:

```bash
cd ~/UsageAI-Bar && git pull
V=$(sed -n 's/^pkgver=//p' linux/packaging/arch/PKGBUILD)
rm -rf ~/usageai-pkg-dev && mkdir -p ~/usageai-pkg-dev && cp linux/packaging/arch/PKGBUILD ~/usageai-pkg-dev/
git archive --prefix="UsageAI-Bar-$V/" -o ~/usageai-pkg-dev/usageai-bar-$V.tar.gz HEAD
cd ~/usageai-pkg-dev && makepkg -si --skipchecksums
```

(`--skipchecksums` burada doğru: arşiv yerel, sha256 yayımlanmış sürüme ait.)

## Doğrula

```bash
usageai-core version          # 0.2.0
usageai-core summary          # bugün, hafta, ay... tablosu (kayıt yoksa sıfırlar)
pacman -Qi usageai-bar | head -3
```

Uygulamayı aç: uygulama menüsünden **UsageAI Bar** ya da terminalde `setsid -f usageai-bar >/dev/null 2>&1` (terminal kapansa da açık kalır).
Tepside robot simgesi belirmeli.

## Deneme kayıtları (AI aracın yoksa ya da kendi verini göstermek istemiyorsan)

```bash
python3 ~/UsageAI-Bar/scripts/demo-logs.py ~/usageai-demo
# Açık uygulamayı kapat (tepsi simgesi → sağ tık → Çık), sonra:
HOME=~/usageai-demo CLAUDE_CONFIG_DIR=~/usageai-demo/.claude CODEX_HOME=~/usageai-demo/.codex \
  XDG_CONFIG_HOME=~/usageai-demo/.config XDG_DATA_HOME=~/usageai-demo/.local/share \
  setsid -f usageai-bar >/dev/null 2>&1
```

Uygulama tek örnek çalışır: açık bir kopya varsa yeni komut yalnız onu öne getirir, önce **Çık**.

## Kaldırma

```bash
sudo pacman -R usageai-bar
rm -rf ~/.config/usageai-bar ~/.local/share/usageai-bar ~/.cache/usageai-bar ~/.local/state/usageai-bar
```

Sonraki adım: [03-test-listesi.md](03-test-listesi.md).
