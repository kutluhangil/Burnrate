# Performans raporu

Burnrate Lite 1.0.0 (1), `io.github.kutluhangil.BurnrateLite`. Denetim: 2026-12-31, macOS 27.3, Xcode 27.3 (27C47), Swift 6.4.4, Go 1.27.5. Mac mini M6, 32 GB. Ölçüm sırasında başka projeler makineyi yoruyordu (yük ortalaması 10–140); süreler bu yüzden üst sınır sayılmalı.
Veri: gerçek loglar, toplam 12,4 milyar token.

## Çekirdek: önce ve sonra

`burnrate-lite-core watch`, ayrı ev klasörüyle; “ağ yok” = yanıt vermeyen vekil sunucu.

| Durum | Önce, ilk anlık görüntü | Sonra |
|---|---|---|
| Ağ yok, kayıt var, önbellek eski (3’er ölçüm) | 37,8–40,4 s | 0,4–0,9 s |
| Ağ var, ilk kurulum | 3,9 s ve 7,6 s | 3,3 s ve 5,9 s |
| Ağ var, ilk kurulum, okuma bitti | 65,6 s ve 66,5 s | 57,0 s ve 60,2 s |

Son iki satırdaki fark ölçüm gürültüsü içinde kalabilir; kazanç sayılmamalı. İlk satırda iki sürüm aynı kayıtla ve aynı ölçüde eskitilmiş önbellekle çalıştı.
İlk okuma, çok log olduğu için yaklaşık bir dakika sürer ve yüzdeyle gösterilir.

## Uygulama (Release, örnek veri, yalıtılmış kopya)

| Ölçüm | Değer |
|---|---|
| Açılıştan ilk pencereye | 0,59–0,96 s (4 deneme) |
| Bellek, panel kapalı | 39–42 MB |
| CPU, panel kapalı, karakter hareketli | %2,1 |
| Bellek, 11 saat açık kalan önceki derleme | 74 MB (en yüksek 105 MB), `leaks` 0 |
| Çekirdek, aynı süre | 47 MB RSS, %1,0 ortalama CPU |
| Kapanan pencere | Önce 1 denetleyici bellekte kalıyordu, şimdi 0 |
| Uygulama / paket boyu | 31 MB / 17,7 MB |

Önceki turda panel açıkken CPU yaklaşık %5 (dövüş), herkes uyurken %0,3 ölçülmüştü; bu turda yeniden ölçülmedi.

## Kalan

- Eski Intel Mac'te ve pilde ölçüm yok.
- Instruments ile iz alınmadı; bellek ve sızıntı `footprint`, `heap`, `leaks` ile ölçüldü.
