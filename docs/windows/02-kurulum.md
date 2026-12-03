# 02 · Kurulum

Sürüm sayfası: <https://github.com/kutluhangil/UsageAI-Bar/releases/tag/v0.3.0>.

Hangi dosya:

```powershell
# [VM] PowerShell
$env:PROCESSOR_ARCHITECTURE      # ARM64 → *-windows-arm64-*; AMD64 → *-windows-amd64-*
```

İndir ve doğrula:

```powershell
# [VM]
$V = "0.3.0"
$A = if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") { "arm64" } else { "amd64" }
$base = "https://github.com/kutluhangil/UsageAI-Bar/releases/download/v$V"
cd $env:USERPROFILE\Downloads
Invoke-WebRequest "$base/UsageAI-Bar-$V-windows-$A-setup.exe" -OutFile "UsageAI-Bar-$V-windows-$A-setup.exe"
Invoke-WebRequest "$base/SHA256SUMS" -OutFile SHA256SUMS
(Get-FileHash "UsageAI-Bar-$V-windows-$A-setup.exe").Hash.ToLower()
Select-String "windows-$A-setup.exe" SHA256SUMS      # iki karma aynı olmalı
```

## A. Kurucu (önerilen)

1. [VM] İndirilen `UsageAI-Bar-0.3.0-windows-<mimari>-setup.exe`'ye çift tıkla.
2. SmartScreen "Windows bilgisayarınızı korudu" derse: **Ek bilgi → Yine de çalıştır**
   (More info → Run anyway). Dosya henüz kod imzalı değil; bu beklenen bir durum.
3. Dil seç (Türkçe/English) → **Yükle** → **Son** ("UsageAI Bar'ı çalıştır" işaretli kalsın).
4. Yönetici izni istenmez. Kurulum yeri: `%LOCALAPPDATA%\Programs\UsageAI Bar`.
   Başlat menüsünde "UsageAI Bar" kısayolu oluşur.

Komutla da olur (sessiz kurulum):

```powershell
# [VM]
cd $env:USERPROFILE\Downloads
.\UsageAI-Bar-$V-windows-$A-setup.exe /S        # $V ve $A yukarıdaki indirme bloğundan
& "$env:LOCALAPPDATA\Programs\UsageAI Bar\UsageAI Bar.exe"
```

## B. Taşınabilir zip

```powershell
# [VM]
cd $env:USERPROFILE\Downloads
Invoke-WebRequest "$base/UsageAI-Bar-$V-windows-$A.zip" -OutFile "UsageAI-Bar-$V-windows-$A.zip"
Expand-Archive ".\UsageAI-Bar-$V-windows-$A.zip" -DestinationPath C:\UsageAI -Force
Unblock-File -Path "C:\UsageAI\UsageAI Bar\*"       # internetten gelen dosya işaretini kaldırır
& "C:\UsageAI\UsageAI Bar\UsageAI Bar.exe"
```

## Doğrula

```powershell
# [VM]
& "$env:LOCALAPPDATA\Programs\UsageAI Bar\usageai-core.exe" version     # 0.3.0 (zip ise C:\UsageAI\UsageAI Bar\)
& "$env:LOCALAPPDATA\Programs\UsageAI Bar\usageai-core.exe" summary     # dönem tablosu (kayıt yoksa sıfırlar)
Get-Process "UsageAI Bar"                                                # uygulama çalışıyor
```

Uygulama açılınca **pencere açılmaz**: görev çubuğunun sağında, saatin solundaki bildirim
alanında piksel bir robot simgesi belirir (README'deki çizim). Windows 11 onu büyük olasılıkla
`^` okunun altına gizler: `^`'a tıkla, robotu görev çubuğuna sürükle. Sol tık paneli açar.

## Gerçek AI aracı yoksa: deneme kayıtları

VM'de Claude Code / Codex yoksa panel boş görünür. Uydurma kayıtlar üret ve uygulamayı onlarla
aç. Gerçek kullanıcı klasörüne dokunmaz.

```powershell
# [VM] 1) Python ve proje kaynakları (deneme betiği için)
winget install -e --id Python.Python.3.13 --accept-source-agreements --accept-package-agreements
# PowerShell'i kapatıp yeniden aç (PATH yenilensin)
cd $env:USERPROFILE\Downloads
Invoke-WebRequest https://github.com/kutluhangil/UsageAI-Bar/archive/refs/heads/main.zip -OutFile src.zip
Expand-Archive .\src.zip -DestinationPath . -Force

# 2) Deneme kayıtları
python .\UsageAI-Bar-main\scripts\demo-logs.py C:\usageai-demo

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

Sonraki adım: [03-test-listesi.md](03-test-listesi.md).
