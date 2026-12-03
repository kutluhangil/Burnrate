# 01 · Windows 11 sanal makinesi

## A. Apple Silicon Mac + VMware Fusion (ARM64)

Apple Silicon yalnız ARM konuk çalıştırır: **Windows 11 ARM64** kurulur. x64 programlar da
Windows'un kendi öykünmesiyle çalışır, ama bu testte uygulamanın **arm64** sürümü kullanılır.

1. [Mac] ISO: <https://www.microsoft.com/software-download/windows11arm64> → dil seç →
   **Windows 11 (multi-edition ISO for Arm64)** indir. (Microsoft'un resmî sayfası; bağlantı 24 saat geçerli.)
2. [Mac] VMware Fusion (13.5 ya da yenisi): **File → New…** → ISO'yu sürükle →
   işletim sistemi **Windows 11 64-bit Arm** seçilir.
   - Şifreleme: Fusion TPM için VM'i şifrelemeyi ister. **Only the files needed to support a TPM**
     seçeneği yeter; parolayı Anahtar Zinciri'ne kaydet.
   - **Customize Settings** → İşlemci 4 çekirdek, Bellek 8 GB, Disk 64 GB.
3. [VM] Kurulum: "Press any key to boot from CD" çıkınca hemen bir tuşa bas. Dil Türkçe ya da
   English, sürüm **Windows 11 Pro**, ürün anahtarı yok ("I don't have a product key") — deneme
   için etkinleştirmesiz kullanılabilir.
4. [VM] Kurulum Microsoft hesabı ister. Bu bir deneme makinesi; sırayla dene, ilk tutanla devam et:
   1. (Pro) **İş veya okul için ayarla → Oturum açma seçenekleri → Bunun yerine etki alanına katıl**
      (Set up for work or school → Sign-in options → Domain join instead): yerel hesap ekranı açılır.
   2. Ağ ekranında `Shift+F10` → `start ms-cxh:localonly` yaz, Enter.
   3. İkisi de yoksa (Microsoft bu yolları sürüm sürüm kapatıyor) bir Microsoft hesabıyla gir.
      Uygulamanın testini etkilemez.
5. [VM] İlk açılıştan sonra: **Virtual Machine → Install VMware Tools** (Fusion menüsü). D:
   sürücüsünde `setup.exe`'yi çalıştır, yeniden başlat. Ekran boyutu ve pano düzelir.
6. [VM] Güncellemeler: **Ayarlar → Windows Update → Güncelleştirmeleri denetle**. WebView2
   Windows 11'de hazır gelir; yine de güncel olsun.

Doğrula:

```powershell
# [VM] PowerShell
$env:PROCESSOR_ARCHITECTURE                # ARM64
(Get-ItemProperty 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' -ErrorAction SilentlyContinue).pv
# WebView2 sürümü (boş çıkarsa 04-sorun-giderme.md, "Pencere boş")
```

## B. Intel/AMD bilgisayar (x64)

Gerçek makinede ya da VMware Workstation / VirtualBox'ta:

1. ISO: <https://www.microsoft.com/software-download/windows11> → **Download Windows 11 Disk Image (ISO) for x64 devices**.
2. VM kuruluyorsa TPM 2.0 ve Güvenli Önyükleme açık olmalı (VMware Workstation: VM'i şifrele +
   TPM ekle; VirtualBox 7: "Windows 11 64-bit" şablonu bunları açar).
3. Kurulum adımları A'daki 3–6 ile aynı. `$env:PROCESSOR_ARCHITECTURE` → `AMD64`.

Sonraki adım: [02-kurulum.md](02-kurulum.md).
