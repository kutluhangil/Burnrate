# 02 · Kurulum

Sürüm sayfası: <https://github.com/kutluhangil/Burnrate/releases/tag/v0.6.0>.

Hangi dosya:

```powershell
# [VM] PowerShell
$env:PROCESSOR_ARCHITECTURE      # ARM64 → *-windows-arm64-*; AMD64 → *-windows-amd64-*
```

İndir ve doğrula:

```powershell
# [VM]
$V = "0.6.0"
$A = if ($env:PROCESSOR_ARCHITECTURE -eq "ARM64") { "arm64" } else { "amd64" }
$base = "https://github.com/kutluhangil/Burnrate/releases/download/v$V"
cd $env:USERPROFILE\Downloads
Invoke-WebRequest "$base/Burnrate-$V-windows-$A-setup.exe" -OutFile "Burnrate-$V-windows-$A-setup.exe"
Invoke-WebRequest "$base/SHA256SUMS" -OutFile SHA256SUMS
(Get-FileHash "Burnrate-$V-windows-$A-setup.exe").Hash.ToLower()
Select-String "windows-$A-setup.exe" SHA256SUMS      # iki karma aynı olmalı
```

## A. Kurucu (önerilen)

1. [VM] İndirilen `Burnrate-0.6.0-windows-<mimari>-setup.exe`'ye çift tıkla.
2. SmartScreen "Windows bilgisayarınızı korudu" derse: **Ek bilgi → Yine de çalıştır**
   (More info → Run anyway). Dosya henüz kod imzalı değil; bu beklenen bir durum.
3. Dil seç (Türkçe/English) → **Yükle** → **Son** ("Burnrate'i çalıştır" işaretli kalsın).
4. Yönetici izni istenmez. Kurulum yeri: `%LOCALAPPDATA%\Programs\Burnrate`.
   Başlat menüsünde "Burnrate" kısayolu oluşur.

Komutla da olur (sessiz kurulum):

```powershell
# [VM]
cd $env:USERPROFILE\Downloads
.\Burnrate-$V-windows-$A-setup.exe /S        # $V ve $A yukarıdaki indirme bloğundan
& "$env:LOCALAPPDATA\Programs\Burnrate\Burnrate.exe"
```

## B. Taşınabilir zip

```powershell
# [VM]
cd $env:USERPROFILE\Downloads
Invoke-WebRequest "$base/Burnrate-$V-windows-$A.zip" -OutFile "Burnrate-$V-windows-$A.zip"
Expand-Archive ".\Burnrate-$V-windows-$A.zip" -DestinationPath C:\Burnrate -Force
Unblock-File -Path "C:\Burnrate\Burnrate\*"       # internetten gelen dosya işaretini kaldırır
& "C:\Burnrate\Burnrate\Burnrate.exe"
```

## Doğrula

```powershell
# [VM]
& "$env:LOCALAPPDATA\Programs\Burnrate\burnrate-core.exe" version     # 0.6.0 (zip ise C:\Burnrate\Burnrate\)
& "$env:LOCALAPPDATA\Programs\Burnrate\burnrate-core.exe" summary     # dönem tablosu (kayıt yoksa sıfırlar)
Get-Process "Burnrate"                                                # uygulama çalışıyor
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
Invoke-WebRequest https://github.com/kutluhangil/Burnrate/archive/refs/heads/main.zip -OutFile src.zip
Expand-Archive .\src.zip -DestinationPath . -Force

# 2) Deneme kayıtları
python .\Burnrate-main\scripts\demo-logs.py C:\burnrate-demo

# 3) Açık uygulamayı kapat (tepsi simgesi → sağ tık → Çık), sonra deneme verisiyle aç
$env:USERPROFILE       = "C:\burnrate-demo"
$env:CLAUDE_CONFIG_DIR = "C:\burnrate-demo\.claude"
$env:CODEX_HOME        = "C:\burnrate-demo\.codex"
$env:BURNRATE_DATA_DIR  = "C:\burnrate-demo\data"
$env:BURNRATE_CONFIG_DIR = "C:\burnrate-demo\config"
& "$env:LOCALAPPDATA\Programs\Burnrate\Burnrate.exe"
```

Not: bu değişkenler yalnız o PowerShell penceresinde geçerlidir. Uygulama tek örnek çalışır;
başka bir kopya açıksa yeni komut yalnız onun panelini açar, bu yüzden önce **Çık**.

## Kaldırma

**Ayarlar → Uygulamalar → Yüklü uygulamalar → Burnrate → Kaldır**, ya da:

```powershell
# [VM]
& "$env:LOCALAPPDATA\Programs\Burnrate\Uninstall.exe" /S
Remove-Item -Recurse -Force "$env:APPDATA\Burnrate", "$env:LOCALAPPDATA\Burnrate" -ErrorAction SilentlyContinue
```

(Kaldırıcı ayarları ve defteri bilerek bırakır; ikinci satır onları da siler.)

Sonraki adım: [03-test-listesi.md](03-test-listesi.md).
