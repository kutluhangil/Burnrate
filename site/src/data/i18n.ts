import { RELEASE, type PlatformId } from "./release"

export type Lang = "tr" | "en"

export interface TourChapter {
  id: string
  name: string
  line: string
  duration: number
}

export interface SiteCopy {
  lang: Lang
  altLangLabel: string
  altLangHref: string
  nav: { label: string; href: string }[]
  hero: {
    eyebrow: string
    left: string
    right: string
    body: string
    ctaByOS: Record<PlatformId, string>
    secondaryCta: string
    meta: string
    productAlt: string
  }
  tour: {
    eyebrow: string
    headingBefore: string
    headingAccent: string
    headingAfter: string
    sub: string
    prev: string
    next: string
    play: string
    pause: string
    of: string
    osLabel: string
    chapters: TourChapter[]
  }
  features: {
    eyebrow: string
    headingBefore: string
    headingAccent: string
    headingAfter: string
    sub: string
    items: {
      icon: "layers" | "coins" | "clock" | "gauge" | "bot" | "refresh" | "layout" | "cpu"
      title: string
      body: string
      tag: string
    }[]
  }
  rules: {
    eyebrow: string
    headingBefore: string
    headingAccent: string
    headingAfter: string
    sub: string
    colRule: string
    colWhy: string
    rows: { rule: string; why: string }[]
  }
  download: {
    eyebrow: string
    headingBefore: string
    headingAccent: string
    headingAfter: string
    sub: string
    yoursBadge: string
    versionLabel: string
    updatesNote: string
    allReleases: string
    cliTitle: string
    cliSub: string
    platforms: {
      id: PlatformId
      name: string
      req: string
      files: { label: string; file: string; primary?: boolean }[]
      tip: string
    }[]
  }
  faq: {
    eyebrow: string
    headingBefore: string
    headingAccent: string
    headingAfter: string
    sub: string
    items: { q: string; a: string }[]
  }
  footer: {
    tagline: string
    license: string
    github: string
    releases: string
    credit: string
  }
}

const v = RELEASE.version
const app = RELEASE.fileName
const pkg = RELEASE.packageName

export const COPY: Record<Lang, SiteCopy> = {
  tr: {
    lang: "tr",
    altLangLabel: "EN",
    altLangHref: "/en/",
    nav: [
      { label: "Tur", href: "#tour" },
      { label: "Özellikler", href: "#features" },
      { label: "İlkeler", href: "#rules" },
      { label: "İndir", href: "#download" },
      { label: "SSS", href: "#faq" },
    ],
    hero: {
      eyebrow: "macOS 26 · Linux · Windows 11 — tek Go çekirdeği",
      left: "Tokenlarını gör.",
      right: "Maliyeti bil.",
      body: "Claude Code, Codex, Antigravity ve Gemini CLI kayıtlarını yerelde okur; API liste fiyatı karşılığını, tokeni, aktif süreyi ve abonelik limitlerini menü çubuğunda canlı gösterir.",
      ctaByOS: {
        macos: "macOS için İndir (.dmg)",
        windows: "Windows için İndir (.exe)",
        linux: "Linux için İndir (.deb)",
      },
      secondaryCta: "Canlı önizlemeyi dene",
      meta: `v${v} · MIT açık kaynak · Hesap ve API anahtarı gerekmez`,
      productAlt: "Burnrate menü çubuğu paneli",
    },
    tour: {
      eyebrow: "01 — Tur",
      headingBefore: "Uygulamayı ",
      headingAccent: "dene.",
      headingAfter: "",
      sub: "Bu pencere gerçek uygulamanın birebir kopyasıdır. Bölümler kendiliğinden ilerler; içeride istediğin yere tıklayabilirsin.",
      prev: "Önceki bölüm",
      next: "Sonraki bölüm",
      play: "Turu oynat",
      pause: "Turu duraklat",
      of: "/",
      osLabel: "İşletim sistemi görünümü",
      chapters: [
        {
          id: "overview",
          name: "Genel Bakış",
          line: "Bugün, hafta, ay, yıl ve tüm geçmiş: nokta matris maliyet, araç başına limitler, token ve harcama grafiği tek ekranda.",
          duration: 6200,
        },
        {
          id: "live",
          name: "Canlı Oturum ve Karakter",
          line: "Bir AI çalışırken karakter de çalışır, boştayken uyur; çalışan oturum listenin başında, tur bitince isteğe bağlı ses.",
          duration: 6400,
        },
        {
          id: "details",
          name: "Araç Sekmeleri",
          line: "Logo sekmesine geç: o aracın limitleri hıza karşı, pencere başına harcama, önceki pencereler ve son oturumlar.",
          duration: 6600,
        },
        {
          id: "quotas",
          name: "Abonelik Limitleri",
          line: "Claude, Codex ve Antigravity limitleri bu cihazda ölçülür: 5 saatlik ve haftalık kullanım, hız ve sıfırlanma; Docker karosu da açılabilir.",
          duration: 6400,
        },
        {
          id: "money",
          name: "Para Birimi ve Bütçe",
          line: "USD, EUR veya TRY arasında anında geçiş; ay sonu tahmini, bütçenin yüzdesi ve planların kaç kat geri ödendiği.",
          duration: 6400,
        },
        {
          id: "settings",
          name: "Ayarlar ve Düzen",
          line: "Ayarlar sayfa sayfa; Düzen'de karoları sürükleyip sırala, gizle ya da geri getir. Güncelleme yalnız tıklayınca denetlenir.",
          duration: 6800,
        },
      ],
    },
    features: {
      eyebrow: "02 — Özellikler",
      headingBefore: "Sade panel, ",
      headingAccent: "derin",
      headingAfter: " ölçüm.",
      sub: "Genel sekmesi yalnız istediğin kutuları gösterir; ayrıntı her aracın kendi sekmesinde ve Pano penceresinde. Yeni DotTiles tasarımı macOS'ta, Linux ve Windows sırada.",
      items: [
        {
          icon: "layers",
          title: "Dört araç, tek sayaç",
          body: "Claude Code, Codex (.jsonl ve .jsonl.zst), Google Antigravity (SQLite/protobuf) ve Gemini CLI diskte otomatik bulunur; geçmiş ledger'da kalır.",
          tag: "Yerel kayıtlar",
        },
        {
          icon: "coins",
          title: "Gerçek API liste fiyatı",
          body: "92 modelde girdi, çıktı, 5 dk / 1 sa önbellek yazma, okuma ve uzun bağlam kademeleri; nokta matris rakamlarla, günde bir models.dev güncellemesi.",
          tag: "USD · EUR · TRY",
        },
        {
          icon: "gauge",
          title: "Limitler bu cihazda ölçülür",
          body: "Claude'un durum satırı (tek tık izin, birebir geri alınır), Codex ve Antigravity kayıtları. Araç başına tek kutu; hız tahmini, dolma ve sıfırlanma saati.",
          tag: "Ağsız",
        },
        {
          icon: "layout",
          title: "Logolu sekmeler ve kendi düzenin",
          body: "Genel, Claude, Codex ve Antigravity sekmeleri; Genel'in kutularını Ayarlar › Düzen'de telefon ana ekranı gibi sürükleyip diz, gizle.",
          tag: "Yeni · v0.6",
        },
        {
          icon: "cpu",
          title: "Mac ve Docker izleme",
          body: "CPU, GPU, bellek, disk, ağ, güç ve fan salt okunur (root yok, fan kontrolü yok); Docker konteynerleri yalnız okuma komutlarıyla. Hepsi Pano penceresinde.",
          tag: "macOS",
        },
        {
          icon: "bot",
          title: "Boşta sıfır CPU karakter",
          body: "Bir AI çalışırken menü çubuğundaki Claude karakteri çalışır, durunca uyur; isteğe bağlı durum sözcükleri, tur sayacı ve tur sonu sesi.",
          tag: "Lottie",
        },
      ],
    },
    rules: {
      eyebrow: "03 — Dürüst Sayılar",
      headingBefore: "Kuralla ",
      headingAccent: "dürüst.",
      headingAfter: "",
      sub: "Bir sayaç ölçtüğü şeyi değiştirmez ve bilmediği fiyatı uydurmaz. Çekirdekteki her kural kodla zorlanır.",
      colRule: "Kural",
      colWhy: "Neden",
      rows: [
        {
          rule: "Kayıtlar yalnız salt okunur açılır (SQLite mode=ro).",
          why: "Çalışan ajanların veritabanına veya oturum dosyalarına asla yazılmaz.",
        },
        {
          rule: "Yalnız token sayaçları, model adı, zaman ve klasör adı okunur.",
          why: "İstem ve yanıt metinleri asla ayrıştırılmaz, saklanmaz ve gösterilmez.",
        },
        {
          rule: "Fiyatı bilinmeyen model + ile işaretlenir, asla $0 sayılmaz.",
          why: "Sıfır yazmak gerçek maliyeti gizler; tokenlar yine eksiksiz sayılır.",
        },
        {
          rule: "Limitler cihazda ölçülür; ağ üzerinden canlı kota isteğe bağlıdır ve kapalı başlar.",
          why: "Fiyat ve kur indirmeleri kapatılabilir; güncelleme denetimi yalnız tıklanınca çalışır.",
        },
        {
          rule: "~/.claude/settings.json yalnız durum satırına İzin verince, yedeklenerek yazılır.",
          why: "Var olan durum satırı arkada çalışmaya devam eder; Geri al dosyayı birebir eski haline getirir.",
        },
        {
          rule: "Mac izleme ve Docker yalnız okur: root yok, yardımcı yok, fan kontrolü yok.",
          why: "Bir sayaç izlediği makineyi değiştirmez; okunamayan sensör tahmin edilmez, eksik görünür.",
        },
        {
          rule: "macOS, Linux ve Windows aynı Go çekirdeğini (burnrate-core) çalıştırır.",
          why: "Üç işletim sisteminde aynı log dosyası her zaman birebir aynı tutarı verir.",
        },
      ],
    },
    download: {
      eyebrow: "04 — İndir",
      headingBefore: "Üç sistem, ",
      headingAccent: "tek çekirdek.",
      headingAfter: "",
      sub: "Kurulum dosyaları doğrudan GitHub Releases üzerinden gelir. Uygulamayı kurmadan terminalde burnrate-core summary ile de kullanabilirsin.",
      yoursBadge: "Senin sistemin",
      versionLabel: "Sürüm",
      updatesNote: "Ayarlar → Güncellemeleri denetle ile yeni sürümler tek tıkla kontrol edilir.",
      allReleases: "Tüm sürümler ve SHA256SUMS",
      cliTitle: "Terminalden anında özet",
      cliSub: "Tek başına Go ikilisi her paketin içinde gelir; betiklerde JSON ya da tabloyla çalışır.",
      platforms: [
        {
          id: "macos",
          name: "macOS",
          req: "macOS 26 · Apple Silicon & Intel evrensel paket",
          files: [{ label: `DMG İndir (v${v})`, file: `${app}-${v}.dmg`, primary: true }],
          tip: "Ad-hoc imzalı: ilk açılışta sağ tık → Aç, ya da terminalde xattr -dr com.apple.quarantine \"/Applications/Burnrate.app\".",
        },
        {
          id: "windows",
          name: "Windows 11",
          req: "Windows 11 · WebView2 (hazır gelir), yönetici izni gerekmez",
          files: [
            { label: "x64 Kurucu (.exe)", file: `${app}-${v}-windows-amd64-setup.exe`, primary: true },
            { label: "ARM64 Kurucu", file: `${app}-${v}-windows-arm64-setup.exe` },
            { label: "Taşınabilir x64 (.zip)", file: `${app}-${v}-windows-amd64.zip` },
          ],
          tip: "İmzasız kurucu ilk açılışta SmartScreen sorar: Ek bilgi → Yine de çalıştır. Kurulum yalnız kullanıcı klasörüne yapılır.",
        },
        {
          id: "linux",
          name: "Linux",
          req: "Ubuntu 24.04+ (GTK 4 / libadwaita) & Arch Linux",
          files: [
            { label: "Ubuntu amd64 (.deb)", file: `${pkg}_${v}_amd64.deb`, primary: true },
            { label: "Ubuntu arm64 (.deb)", file: `${pkg}_${v}_arm64.deb` },
            { label: "Arch PKGBUILD", file: "PKGBUILD" },
          ],
          tip: `Kurulum: sudo apt install ./${pkg}_*.deb · Arch: makepkg -si. Tepsi için AppIndicator veya KDE Plasma desteklenir.`,
        },
      ],
    },
    faq: {
      eyebrow: "05 — Sorular",
      headingBefore: "Kısa ",
      headingAccent: "yanıtlar.",
      headingAfter: "",
      sub: "En sık sorulan beş teknik soru.",
      items: [
        {
          q: "Sabit abonelik ödüyorum; neden API tutarı gösteriyor?",
          a: "Abonelikler gerçek tüketimi gizler. Burnrate her isteği modelin güncel API liste fiyatıyla hesaplar (~ ile işaretlenir). Ayarlar'a aylık abonelik ücretini girersen planının kaç katı değer aldığını da gösterir.",
        },
        {
          q: "Konuşmalarımı, kodumu veya API anahtarlarımı okuyor mu?",
          a: "Hayır. Yalnız kullanım sayaçları, model adı, zaman damgası, klasör adı ve limit okumaları okunur; istem/yanıt metinleri ayrıştırılmaz. Limitler cihazda ölçülür. Ağ üzerinden canlı kota varsayılan kapalıdır; açarsan kayıtlı girişi salt okunur kullanıp yalnız api.anthropic.com / chatgpt.com'a sorar, token yenilemez.",
        },
        {
          q: "Eski log dosyaları silinirse geçmişim kaybolur mu?",
          a: "Hayır. Çekirdek günlük toplamları ve aktif dakika haritasını ledger.gob birikim defterinde tutar. Claude veya Codex eski kayıtları temizlese bile günlük geçmişin kalır.",
        },
        {
          q: "macOS veya Windows ilk açılışta neden uyarı veriyor?",
          a: "Proje bağımsız ve ücretsiz açık kaynak geliştiriliyor; ücretli Developer ID / Authenticode sertifikası henüz eklenmedi. Tüm kurulum dosyalarının SHA256 doğrulamaları ve kaynak kod GitHub'da açıktır.",
        },
        {
          q: "Güncellemeleri denetle arka planda sürekli internete çıkıyor mu?",
          a: "Hayır. Güncelleme denetimi tamamen isteğe bağlıdır ve yalnızca Ayarlar'da düğmeye tıkladığında GitHub Releases son sürüm bilgisini okur.",
        },
      ],
    },
    footer: {
      tagline: "AI kodlama araçları için yerel menü çubuğu sayacı. Anthropic, OpenAI veya Google ile bağlantılı değildir.",
      license: "MIT Lisansı",
      github: "GitHub",
      releases: "Sürümler",
      credit: "Hero düzeni SplitGapHero · Yayın: macmini-server",
    },
  },
  en: {
    lang: "en",
    altLangLabel: "TR",
    altLangHref: "/",
    nav: [
      { label: "Tour", href: "#tour" },
      { label: "Features", href: "#features" },
      { label: "Rules", href: "#rules" },
      { label: "Download", href: "#download" },
      { label: "FAQ", href: "#faq" },
    ],
    hero: {
      eyebrow: "macOS 26 · Linux · Windows 11 — one Go core",
      left: "Every token.",
      right: "Priced live.",
      body: "Reads local logs of Claude Code, Codex, Antigravity and Gemini CLI to show API list-price equivalent, tokens, active time and subscription limits right in your menu bar.",
      ctaByOS: {
        macos: "Download for macOS (.dmg)",
        windows: "Download for Windows (.exe)",
        linux: "Download for Linux (.deb)",
      },
      secondaryCta: "Try the live tour",
      meta: `v${v} · MIT open source · No account or API key required`,
      productAlt: "Burnrate menu bar panel",
    },
    tour: {
      eyebrow: "01 — Tour",
      headingBefore: "Take the ",
      headingAccent: "tour.",
      headingAfter: "",
      sub: "This window is a faithful copy of the real app. Chapters move on by themselves; click anything inside.",
      prev: "Previous chapter",
      next: "Next chapter",
      play: "Play tour",
      pause: "Pause tour",
      of: "/",
      osLabel: "Operating system view",
      chapters: [
        {
          id: "overview",
          name: "Overview",
          line: "Today, week, month, year and all history: a dot-matrix cost, limits per tool, tokens and the spend chart on one screen.",
          duration: 6200,
        },
        {
          id: "live",
          name: "Live Session & Character",
          line: "While an AI tool works the character works too, and sleeps when it stops; the working session leads the list and an optional sound ends a turn.",
          duration: 6400,
        },
        {
          id: "details",
          name: "Tool Tabs",
          line: "Switch to a logo tab: that tool's limits against pace, spend per window, the windows before and recent sessions.",
          duration: 6600,
        },
        {
          id: "quotas",
          name: "Subscription Limits",
          line: "Claude, Codex and Antigravity limits measured on this device: 5-hour and weekly use, pace and reset times; a Docker tile is one click away.",
          duration: 6400,
        },
        {
          id: "money",
          name: "Currency & Budget",
          line: "Instant USD, EUR and TRY via daily ECB rates; the month-end forecast, the budget used and how many times your plans paid back.",
          duration: 6400,
        },
        {
          id: "settings",
          name: "Settings & Layout",
          line: "Settings page by page; on Layout drag tiles into order, hide them or bring them back. Updates are checked only when you click.",
          duration: 6800,
        },
      ],
    },
    features: {
      eyebrow: "02 — Features",
      headingBefore: "Quiet panel, ",
      headingAccent: "exact",
      headingAfter: " meter.",
      sub: "Overview shows only the boxes you want; the detail lives in each tool's tab and the Dashboard window. The new DotTiles design is on macOS, with Linux and Windows next.",
      items: [
        {
          icon: "layers",
          title: "Four tools, one meter",
          body: "Automatically finds Claude Code, Codex (.jsonl and .jsonl.zst), Google Antigravity (SQLite/protobuf) and Gemini CLI on disk; a ledger keeps history.",
          tag: "Local logs",
        },
        {
          icon: "coins",
          title: "Public API list pricing",
          body: "92 models with input, output, 5-minute & 1-hour cache writes, cache reads and long-context tiers, in dot-matrix numerals; daily models.dev refresh.",
          tag: "USD · EUR · TRY",
        },
        {
          icon: "gauge",
          title: "Limits measured on device",
          body: "Claude's status line (one click to allow, undone exactly), Codex and Antigravity logs. One tile per tool with pace, run-out and reset times.",
          tag: "No network",
        },
        {
          icon: "layout",
          title: "Logo tabs, your layout",
          body: "Overview, Claude, Codex and Antigravity tabs; drag Overview's boxes like a home screen in Settings › Layout, or hide them.",
          tag: "New · v0.6",
        },
        {
          icon: "cpu",
          title: "Mac and Docker monitor",
          body: "CPU, GPU, memory, disk, network, power and fan, read-only (no root, no fan control); Docker through read-only commands. All in the Dashboard window.",
          tag: "macOS",
        },
        {
          icon: "bot",
          title: "Zero-CPU idle character",
          body: "The Claude character works in the menu bar while an AI works and sleeps when it stops; optional status words, turn timer and end-of-turn sound.",
          tag: "Lottie",
        },
      ],
    },
    rules: {
      eyebrow: "03 — Honest Numbers",
      headingBefore: "Honest ",
      headingAccent: "by rule.",
      headingAfter: "",
      sub: "A meter never mutates what it measures and never fakes a price. Every rule is enforced in the core binary.",
      colRule: "Rule",
      colWhy: "Why",
      rows: [
        {
          rule: "Logs are opened read-only (SQLite mode=ro).",
          why: "Never touches or locks active agent databases or session files.",
        },
        {
          rule: "Only token counts, model names, timestamps and folder names are read.",
          why: "Prompts and replies are never parsed, stored or shown.",
        },
        {
          rule: "Unknown models are marked with +, never priced as $0.",
          why: "A zero understates cost; tokens still count in full.",
        },
        {
          rule: "Limits are measured on the device; live quota over the network is opt-in and off.",
          why: "Price and FX downloads can be turned off; update checks run only when you click.",
        },
        {
          rule: "~/.claude/settings.json is written only after you allow the status line, with a backup.",
          why: "An existing status line keeps running behind ours; Undo restores the file exactly.",
        },
        {
          rule: "The Mac monitor and Docker only read: no root, no helper, no fan control.",
          why: "A meter never changes the machine it watches; an unreadable sensor shows as missing.",
        },
        {
          rule: "macOS, Linux and Windows share one Go core (burnrate-core).",
          why: "The same log file produces the exact same number on all three platforms.",
        },
      ],
    },
    download: {
      eyebrow: "04 — Download",
      headingBefore: "Three systems, ",
      headingAccent: "one core.",
      headingAfter: "",
      sub: "Installers come directly from GitHub Releases. Every package also ships the standalone burnrate-core CLI.",
      yoursBadge: "Your system",
      versionLabel: "Version",
      updatesNote: "Check for new releases anytime from Settings → Check for updates.",
      allReleases: "All releases & SHA256SUMS",
      cliTitle: "Instant terminal summary",
      cliSub: "The Go core runs standalone too — inspect tables or pipe JSON snapshots in scripts.",
      platforms: [
        {
          id: "macos",
          name: "macOS",
          req: "macOS 26 · Universal binary (Apple Silicon & Intel)",
          files: [{ label: `Download DMG (v${v})`, file: `${app}-${v}.dmg`, primary: true }],
          tip: "Ad-hoc signed: right-click → Open on first launch, or run xattr -dr com.apple.quarantine \"/Applications/Burnrate.app\".",
        },
        {
          id: "windows",
          name: "Windows 11",
          req: "Windows 11 · Uses built-in WebView2, no admin rights required",
          files: [
            { label: "x64 Installer (.exe)", file: `${app}-${v}-windows-amd64-setup.exe`, primary: true },
            { label: "ARM64 Installer", file: `${app}-${v}-windows-arm64-setup.exe` },
            { label: "Portable x64 (.zip)", file: `${app}-${v}-windows-amd64.zip` },
          ],
          tip: "Unsigned installer triggers SmartScreen once: click More info → Run anyway. Installs per-user into LocalAppData.",
        },
        {
          id: "linux",
          name: "Linux",
          req: "Ubuntu 24.04+ (GTK 4 / libadwaita) & Arch Linux",
          files: [
            { label: "Ubuntu amd64 (.deb)", file: `${pkg}_${v}_amd64.deb`, primary: true },
            { label: "Ubuntu arm64 (.deb)", file: `${pkg}_${v}_arm64.deb` },
            { label: "Arch PKGBUILD", file: "PKGBUILD" },
          ],
          tip: `Install: sudo apt install ./${pkg}_*.deb · Arch: makepkg -si. Tray works with Ubuntu AppIndicator or KDE Plasma.`,
        },
      ],
    },
    faq: {
      eyebrow: "05 — Questions",
      headingBefore: "Short ",
      headingAccent: "answers.",
      headingAfter: "",
      sub: "Five technical questions people ask first.",
      items: [
        {
          q: "I pay a flat subscription — why show API prices?",
          a: "Subscriptions hide real consumption. Burnrate prices each request at the model's public API rate (prefixed with ~). Enter your monthly fees in Settings to see how many times your plan paid for itself.",
        },
        {
          q: "Does it read my prompts, code or credentials?",
          a: "No. Only token counters, model ids, timestamps, folder names and limit readings are read; prompts and replies are never parsed. Limits are measured on the device. Live quota over the network is off by default; if enabled, stored sign-ins are read-only and sent only to api.anthropic.com or chatgpt.com without refreshing tokens.",
        },
        {
          q: "What happens if old log files are deleted?",
          a: "Your daily totals and active minute bitmaps survive in ledger.gob, so history stays intact even after Claude Code or Codex prunes old sessions.",
        },
        {
          q: "Why does macOS Gatekeeper or Windows SmartScreen ask on first launch?",
          a: "Burnrate is free, independent open-source software and does not yet carry a paid Developer ID or Authenticode certificate. Full source and SHA256SUMS are published on GitHub.",
        },
        {
          q: "Does Check for updates phone home in the background?",
          a: "No. It never checks automatically — it queries GitHub Releases only when you click the button in Settings.",
        },
      ],
    },
    footer: {
      tagline: "A local menu bar meter for AI coding tools. Not affiliated with Anthropic, OpenAI or Google.",
      license: "MIT License",
      github: "GitHub",
      releases: "Releases",
      credit: "Hero layout by SplitGapHero · Self-hosted on macmini-server",
    },
  },
}
