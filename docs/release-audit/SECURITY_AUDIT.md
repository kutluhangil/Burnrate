# Güvenlik denetimi

Burnrate Lite 1.0.0 (1), `io.github.kutluhangil.BurnrateLite`. Denetim: 2026-12-31, macOS 27.3, Xcode 27.3 (27C47), Swift 6.4.4, Go 1.27.5. Ölçüt: OWASP MASVS başlıkları, macOS'a uyarlanarak.

| Başlık | Sonuç | Kanıt |
|---|---|---|
| Depodaki ve geçmişteki sırlar | PASS | `gitleaks git`: 102 commit, sızıntı yok; ayrı desen taraması boş |
| İkilideki sırlar ve yasak dizgiler | PASS | `scripts/appstore-lite.sh`, `check_app`: üç ikilide `strings` taraması |
| Sandbox ve yetkiler | PASS | Uygulama: sandbox, uygulama grubu, yer imi, seçilen dosya, giden ağ. Yardımcı: yalnız sandbox + inherit. Widget: sandbox + grup |
| Dosya erişimi | PASS | `FolderAccess.swift`: salt okunur, güvenlik kapsamlı yer imi |
| Kimlik bilgileri | PASS | `auth.json` ve `oauth_creds.json` okunmaz; `~/.claude.json`'dan yalnız yüzde, sıfırlanma ve ölçüm zamanı çözülür |
| Ağ | PASS | Yalnız HTTPS: `models.dev`, `api.frankfurter.dev`. ATS istisnası yok. Yanıt boyu 64 MB ve 64 KB ile, süre 15 ve 20 saniyeyle sınırlı |
| Girdi doğrulama | PASS (düzeltildi) | STAB-02, STAB-03; `FuzzRead`, `FuzzRecords`, `FuzzReadings` |
| Komut ve kod çalıştırma | PASS | Yalnız paket içindeki yardımcı başlatılır; dışarıdan kod inmez |
| Bağlantı şeması | PASS | Kayıtlı şema yok; widget tıklaması yalnız paneli açar, adresin içeriği kullanılmaz |
| Günlükler | PASS | Lite kaynaklarında `print`, `NSLog` yok; yardımcının hata çıktısı atılır |
| WebView, sunucu, oturum | NOT APPLICABLE | Uygulamada yok |
| Bağımlılıklar | PASS (düzeltildi) | Doğrudan iki Go modülü, `go.sum` kilitli; Swift tarafında üçüncü taraf yok; `govulncheck` temiz |
| Sertleştirilmiş çalışma zamanı | PASS | `ENABLE_HARDENED_RUNTIME: YES` |

Sertifika sabitleme önerilmez: inen veri gizli değildir ve üçüncü taraf sertifikası değişince fiyatlar durur.
`ledger.gob` şifrelenmez: sandbox kabında durur, istem ya da yanıt metni içermez; proje klasörü adları içerir.

## Bulgular

| ID | Önem | Bulgu | Durum |
|---|---|---|---|
| STAB-01 | P1 | İlk sayılar ağı bekliyordu | DÜZELTİLDİ |
| LEG-01 | P1 | Açık kaynak lisans metinleri dağıtılmıyordu | DÜZELTİLDİ |
| SEC-01 | P2 | Go 1.27.4 standart kütüphanesinde bilinen 4 açık | DÜZELTİLDİ |
| STAB-02 | P2 | Bozuk tarih çekirdeği sonsuz döngüye sokabilirdi | DÜZELTİLDİ |
| STAB-03 | P2 | Bozuk token sayıları toplamları taşırabilirdi | DÜZELTİLDİ |
| STAB-04 | P2 | Fiyat tablosu kilitsiz okunuyordu | DÜZELTİLDİ |
| STAB-05 | P3 | İleri tarihli önbellek hiç yenilenmezdi | DÜZELTİLDİ |
| SEC-02 | P3 | İmza anahtarları `.gitignore`'da yoktu | DÜZELTİLDİ |

Ayrıntı: `RELEASE_READINESS_REPORT.md`.
