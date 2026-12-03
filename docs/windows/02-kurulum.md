# 02 · Kurulum

Önce sürüm yayımlanmış mı bak: <https://github.com/kutluhangil/UsageAI-Bar/releases>.
`v0.2.0` (ya da daha yenisi) varsa oradan indir. Yoksa Kutluhan dosyaları Mac'te üretir ve
VM'e kopyalar (en altta "Mac'te üretme").

Hangi dosya:

```powershell
# [VM] PowerShell
$env:PROCESSOR_ARCHITECTURE      # ARM64 → *-windows-arm64-*; AMD64 → *-windows-amd64-*
```

## A. Kurucu (önerilen)

1. [VM] `UsageAI-Bar-0.2.0-windows-<mimari>-setup.exe`'yi indir, çift tıkla.
2. SmartScreen "Windows bilgisayarınızı korudu" derse: **Ek bilgi → Yine de çalıştır**
   (More info → Run anyway). Dosya henüz kod imzalı değil; bu beklenen bir durum.
3. Dil seç (Türkçe/English) → **Yükle** → **Son** ("UsageAI Bar'ı çalıştır" işaretli kalsın).
4. Yönetici izni istenmez. Kurulum yeri: `%LOCALAPPDATA%\Programs\UsageAI Bar`.
   Başlat menüsünde "UsageAI Bar" kısayolu oluşur.

Komutla da olur (sessiz kurulum):

```powershell
# [VM]
cd $env:USERPROFILE\Downloads
.\UsageAI-Bar-0.2.0-windows-arm64-setup.exe /S
& "$env:LOCALAPPDATA\Programs\UsageAI Bar\UsageAI Bar.exe"
```

## B. Taşınabilir zip

```powershell
# [VM]
cd $env:USERPROFILE\Downloads
Expand-Archive .\UsageAI-Bar-0.2.0-windows-arm64.zip -DestinationPath C:\UsageAI -Force
Unblock-File -Path "C:\UsageAI\UsageAI Bar\*"       # internetten gelen dosya işaretini kaldırır
& "C:\UsageAI\UsageAI Bar\UsageAI Bar.exe"
```

## Doğrula

```powershell
# [VM]
& "$env:LOCALAPPDATA\Programs\UsageAI Bar\usageai-core.exe" version     # 0.2.0 (zip ise C:\UsageAI\UsageAI Bar\)
& "$env:LOCALAPPDATA\Programs\UsageAI Bar\usageai-core.exe" summary     # dönem tablosu (kayıt yoksa sıfırlar)
Get-Process "UsageAI Bar"                                                # uygulama çalışıyor
```

Görev çubuğunun sağında (saat yanında) piksel bir robot simgesi belirir. Görünmüyorsa `^`
okuna tıkla; simgeyi oradan görev çubuğuna sürükleyebilirsin.

## Gerçek AI aracı yoksa: deneme kayıtları

VM'de Claude Code / Codex yoksa panel boş görünür. Uydurma kayıtlar üret ve uygulamayı onlarla
aç. Gerçek kullanıcı klasörüne dokunmaz.

```powershell
# [VM] 1) Python ve proje kaynakları
winget install -e --id Python.Python.3.13 --accept-source-agreements --accept-package-agreements
# PowerShell'i kapatıp yeniden aç (PATH yenilensin)
cd $env:USERPROFILE\Downloads
Invoke-WebRequest https://github.com/kutluhangil/UsageAI-Bar/archive/refs/heads/main.zip -OutFile src.zip
Expand-Archive .\src.zip -DestinationPath . -Force

# 2) Deneme kayıtları
py .\UsageAI-Bar-main\scripts\demo-logs.py C:\usageai-demo

# 3) Açık uygulamayı kapat (tepsi simgesi → sağ tık → Çık), sonra deneme verisiyle aç
$env:USERPROFILE       = "C:\usageai-demo"
$env:CLAUDE_CONFIG_DIR = "C:\usageai-demo\.claude"
$env:CODEX_HOME        = "C:\usageai-demo\.codex"
$env:USAGEAI_DATA_DIR  = "C:\usageai-demo\data"
$env:USAGEAI_CONFIG_DIR = "C:\usageai-demo\config"
& "$env:LOCALAPPDATA\Programs\UsageAI Bar\UsageAI Bar.exe"
```

Not: bu değişkenler yalnız o PowerShell penceresinde geçerlidir. Uygulama tek örnek çalışır;
başka bir kopya açıksa yeni komut yalnız onun panelini açar, bu yüzden önce **Çık**.

## Kaldırma

**Ayarlar → Uygulamalar → Yüklü uygulamalar → UsageAI Bar → Kaldır**, ya da:

```powershell
# [VM]
& "$env:LOCALAPPDATA\Programs\UsageAI Bar\Uninstall.exe" /S
Remove-Item -Recurse -Force "$env:APPDATA\UsageAI-Bar", "$env:LOCALAPPDATA\UsageAI-Bar" -ErrorAction SilentlyContinue
```

(Kaldırıcı ayarları ve defteri bilerek bırakır; ikinci satır onları da siler.)

## Mac'te üretme (sürüm yayımlanmadıysa)

```bash
# [Mac] depo kökünde
go install github.com/wailsapp/wails/v3/cmd/wails3@v3.1.0   # bir kez
brew install makensis                                        # bir kez
scripts/build-windows.sh 0.2.0                               # dist/windows/ altına 4 dosya
```

Dosyaları VM'e taşımak için VMware Tools'un sürükle-bırak özelliği ya da paylaşılan klasör
(**Virtual Machine → Settings → Sharing**) yeter.

Sonraki adım: [03-test-listesi.md](03-test-listesi.md).
