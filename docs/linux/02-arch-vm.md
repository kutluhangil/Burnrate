# 02 · Arch Linux sanal makinesi

İki durum var:

- **Apple Silicon Mac + VMware Fusion → Arch Linux ARM (aarch64).** Resmî Arch Linux yalnız
  x86_64'tür; ARM için topluluk projesi **Arch Linux ARM** (ALARM) kullanılır.
- **Intel/AMD bilgisayar → Arch Linux (x86_64).** Kutluhan'ın arkadaşının makinesi. En sonda.

## ArchLinuxARM-aarch64-latest.tar.gz hakkında

`http://os.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz` geçerli ve resmî bir dosyadır,
ama **önyüklenebilir bir ISO değildir**. İçinde hazır bir kök dosya sistemi (rootfs) vardır.
VMware'de doğrudan açılmaz; bir canlı sistemden diske açılır ve önyükleyici elle kurulur
(aşağıda Yol B). Daha kolay olan Yol A'dır.

## Yol A (önerilen): archboot aarch64 ISO

archboot, bir Arch geliştiricisinin hazırladığı ve UEFI ile açılan bir kurulum ISO'sudur.
aarch64 sürümü Arch Linux ARM kurar. VMware Fusion'ın ARM sanal makineleri UEFI kullanır, ikisi uyumlu.

1. [Mac] <https://archboot.com> → **Download** → **aarch64** klasöründen en yeni `.iso`'yu indir.
   Aynı klasördeki `sha256sum.txt` ile doğrula: `shasum -a 256 archboot-*.iso`.
2. [Mac] Fusion: **File → New…** → ISO → **Other Linux 6.x kernel 64-bit Arm**. Kaynaklar:
   4 çekirdek, 8 GB, 40 GB disk, 3D açık.
3. [VM] ISO açılınca `setup` başlar (başlamazsa `setup` yaz). Sırayla:
   - Ağ: kablolu (VMware NAT) otomatik gelir.
   - Disk: **Auto-Prepare** → GPT + UEFI, tek disk.
   - Paketler: **base** ve önerilenler. archboot paketleri ALARM aynalarından indirir, ağ gerekir.
   - Önyükleyici: **systemd-boot** ya da **GRUB (UEFI)**. İkisi de olur.
   - root parolası ve bir kullanıcı oluştur.
4. Yeniden başlat, ISO'yu Fusion'da çıkar (**Virtual Machine → CD/DVD → Disconnect**).

## Yol B (yedek): indirilen rootfs tarball'ı ile elle kurulum

Yol A tutmazsa. Bir **Ubuntu ARM64 canlı ISO**'su ile açılır, VM'in diski hazırlanır.

[VM, Ubuntu canlı oturumu, "Try Ubuntu"]

```bash
sudo -i
apt update && apt install -y arch-install-scripts libarchive-tools dosfstools
DISK=/dev/nvme0n1      # lsblk ile kontrol et; VMware'de nvme0n1 ya da sda olur
sgdisk -Z $DISK
sgdisk -n1:0:+512M -t1:ef00 -n2:0:0 -t2:8300 $DISK
mkfs.vfat -F32 ${DISK}p1 && mkfs.ext4 -F ${DISK}p2     # sda ise: ${DISK}1, ${DISK}2
mount ${DISK}p2 /mnt && mkdir -p /mnt/boot && mount ${DISK}p1 /mnt/boot
curl -LO http://os.archlinuxarm.org/os/ArchLinuxARM-aarch64-latest.tar.gz
bsdtar -xpf ArchLinuxARM-aarch64-latest.tar.gz -C /mnt
genfstab -U /mnt >> /mnt/etc/fstab
arch-chroot /mnt
```

[VM, chroot içinde]

```bash
pacman-key --init && pacman-key --populate archlinuxarm
pacman -Syu --noconfirm grub efibootmgr
grub-install --target=arm64-efi --efi-directory=/boot --removable
grub-mkconfig -o /boot/grub/grub.cfg
passwd            # root parolası; tarball'daki hazır hesaplar: root/root ve alarm/alarm
exit
```

`--removable` önemli: VMware'in UEFI belleği kaydı tutmasa da disk açılır. Sonra
`umount -R /mnt`, ISO'yu çıkar, yeniden başlat.

## Her iki yoldan sonra: masaüstü

[VM, root ya da sudo ile]

```bash
pacman -Syu --noconfirm
pacman -S --needed --noconfirm sudo git base-devel
```

Birini seç:

```bash
# GNOME
pacman -S --needed --noconfirm gnome gdm gnome-shell-extension-appindicator
systemctl enable --now gdm
```

```bash
# KDE Plasma
pacman -S --needed --noconfirm plasma-meta sddm konsole
systemctl enable --now sddm
```

İsteğe bağlı, pano ve ekran boyutu için: `pacman -S open-vm-tools gtkmm3 && systemctl enable --now vmtoolsd`
(ALARM'da paket yoksa geç).

GNOME'da tepsi simgesi için eklentiyi aç (KDE'de gerekmez):

```bash
gnome-extensions enable appindicatorsupport@rgcjonas.gmail.com
```

Oturumu kapatıp aç. Masaüstünü doğrula: `echo "$XDG_CURRENT_DESKTOP / $XDG_SESSION_TYPE"`.

## Intel/AMD (x86_64) Arch

1. <https://archlinux.org/download/> → ISO (`archlinux-*-x86_64.iso`).
2. VM ya da gerçek makinede ISO'yu aç, `archinstall` yaz. Rehberli kurulumda
   **Profile → Desktop → GNOME** ya da **KDE Plasma** seç, ses ve ağ için varsayılanları bırak.
3. Yeniden başlattıktan sonra yukarıdaki "masaüstü" bölümündeki tepsi eklentisi adımı aynıdır.

Sonraki adım: [03-kurulum.md](03-kurulum.md).
