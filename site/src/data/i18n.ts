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
      icon: "layers" | "coins" | "clock" | "gauge" | "bot" | "refresh"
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
      body: "Claude Code, Codex, Antigravity ve Gemini CLI kayıtlarını yerelde okur; API liste fiyatı karşılığını, harcanan tokeni ve aktif süreyi menü çubuğunda canlı gösterir.",
      ctaByOS: {
        macos: "macOS için İndir (.dmg)",
        windows: "Windows için İndir (.exe)",
        linux: "Linux için İndir (.deb)",
      },
      secondaryCta: "Canlı önizlemeyi dene",
      meta: `v${v} · MIT açık kaynak · Hesap ve API anahtarı gerekmez`,
      productAlt: "UsageAI Bar menü çubuğu paneli",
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
          name: "Dönemler ve Grafik",
          line: "Bugün, hafta, ay, yıl ve tüm geçmiş arasında geçiş yap; yığılı çubukların üzerine gelip günü oku.",
          duration: 6200,
        },
        {
          id: "live",
          name: "Canlı Oturum ve Bit",
          line: "Herhangi bir AI çalışırken menü çubuğunda 12×12 piksel Bit yürür, tur bitince zıplar; boşta %0 CPU.",
          duration: 6400,
        },
        {
          id: "details",
          name: "Araç Ayrıntıları ve Projeler",
          line: "Bir araca tıkla: girdi, çıktı, önbellek, en çok kullanılan model ve dönemin en pahalı proje klasörleri.",
          duration: 6600,
        },
        {
          id: "quotas",
          name: "Abonelik Limitleri",
          line: "İsteğe bağlı: Claude, Codex ve Antigravity 5 saatlik ve haftalık kota yüzdeleri, sıfırlanma geri sayımıyla.",
          duration: 6400,
        },
        {
          id: "money",
          name: "Para Birimi ve Bütçe",
          line: "USD, EUR veya TRY arasında anında geçiş; günlük bütçe çipi ve abonelik ücretinin API değeri çarpanı.",
          duration: 6400,
        },
        {
          id: "settings",
          name: "Ayarlar ve Güncellemeler",
          line: "Sade varsayılan panel; ek bölümler, karakter seçimi ve tek tıkla GitHub Releases güncelleme denetimi.",
          duration: 6800,
        },
      ],
    },
    features: {
      eyebrow: "02 — Özellikler",
      headingBefore: "Sade panel, ",
      headingAccent: "derin",
      headingAfter: " ölçüm.",
      sub: "Varsayılan görünüm temiz kalır. Ayrıntı, proje, 30 gün ve kota bölümleri Ayarlar'dan tek anahtarla açılır.",
      items: [
        {
          icon: "layers",
          title: "Dört araç, tek sayaç",
          body: "Claude Code, Codex (.jsonl ve .jsonl.zst), Google Antigravity (SQLite/protobuf) ve Gemini CLI diskte otomatik bulunur.",
          tag: "Yerel kayıtlar",
        },
        {
          icon: "coins",
          title: "Gerçek API liste fiyatı",
          body: "92 modelde girdi, çıktı, 5 dk / 1 sa önbellek yazma, okuma ve uzun bağlam kademeleri; günde bir models.dev güncellemesi.",
          tag: "USD · EUR · TRY",
        },
        {
          icon: "clock",
          title: "Silinmeyen geçmiş ve süre",
          body: "5 dakikaya kadar molaları sayan aktif süre hesabı ve günlük birikim defteri (ledger.gob); eski loglar silinse de geçmiş kalır.",
          tag: "Kalıcı defter",
        },
        {
          icon: "gauge",
          title: "Abonelik limitleri ve bütçe",
          body: "İsteğe bağlı Claude, Codex ve Antigravity kota çubukları; %80 ve %100 bütçe uyarısı ve aylık abonelik getiri çarpanı.",
          tag: "İsteğe bağlı",
        },
        {
          icon: "bot",
          title: "Boşta %0 CPU karakter",
          body: "Hook kurmadan log büyümesini izler. Bir AI yazarken Bit, Orbit veya Çubuklar hareket eder; sessizken zamanlayıcı kapanır.",
          tag: "Bit · Orbit · Bars",
        },
        {
          icon: "refresh",
          title: "Tek tık güncelleme ve dışa aktarma",
          body: "Ayarlar'da yalnız tıklanınca çalışan GitHub Releases denetimi, CSV/JSON dışa aktarma ve ⌥⌘U panel kısayolu.",
          tag: "Yeni · v0.3",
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
          rule: "Arka planda gizli ağ isteği yok; fiyat ve kur indirimi kapatılabilir.",
          why: "Abonelik limitleri varsayılan kapalıdır; güncelleme denetimi yalnız tıklanınca çalışır.",
        },
        {
          rule: "macOS, Linux ve Windows aynı Go çekirdeğini (usageai-core) çalıştırır.",
          why: "Üç işletim sisteminde aynı log dosyası her zaman birebir aynı tutarı verir.",
        },
      ],
    },
    download: {
      eyebrow: "04 — İndir",
      headingBefore: "Üç sistem, ",
      headingAccent: "tek çekirdek.",
      headingAfter: "",
      sub: "Kurulum dosyaları doğrudan GitHub Releases üzerinden gelir. Uygulamayı kurmadan terminalde usageai-core summary ile de kullanabilirsin.",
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
          files: [{ label: `DMG İndir (v${v})`, file: `UsageAI-Bar-${v}.dmg`, primary: true }],
          tip: "Ad-hoc imzalı: ilk açılışta sağ tık → Aç, ya da terminalde xattr -dr com.apple.quarantine \"/Applications/UsageAI Bar.app\".",
        },
        {
          id: "windows",
          name: "Windows 11",
          req: "Windows 11 · WebView2 (hazır gelir), yönetici izni gerekmez",
          files: [
            { label: "x64 Kurucu (.exe)", file: `UsageAI-Bar-${v}-windows-amd64-setup.exe`, primary: true },
            { label: "ARM64 Kurucu", file: `UsageAI-Bar-${v}-windows-arm64-setup.exe` },
            { label: "Taşınabilir x64 (.zip)", file: `UsageAI-Bar-${v}-windows-amd64.zip` },
          ],
          tip: "İmzasız kurucu ilk açılışta SmartScreen sorar: Ek bilgi → Yine de çalıştır. Kurulum yalnız kullanıcı klasörüne yapılır.",
        },
        {
          id: "linux",
          name: "Linux",
          req: "Ubuntu 24.04+ (GTK 4 / libadwaita) & Arch Linux",
          files: [
            { label: "Ubuntu amd64 (.deb)", file: `usageai-bar_${v}_amd64.deb`, primary: true },
            { label: "Ubuntu arm64 (.deb)", file: `usageai-bar_${v}_arm64.deb` },
            { label: "Arch PKGBUILD", file: "PKGBUILD" },
          ],
          tip: "Kurulum: sudo apt install ./usageai-bar_*.deb · Arch: makepkg -si. Tepsi için AppIndicator veya KDE Plasma desteklenir.",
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
          a: "Abonelikler gerçek tüketimi gizler. UsageAI Bar her isteği modelin güncel API liste fiyatıyla hesaplar (~ ile işaretlenir). Ayarlar'a aylık abonelik ücretini girersen planının kaç katı değer aldığını da gösterir.",
        },
        {
          q: "Konuşmalarımı, kodumu veya API anahtarlarımı okuyor mu?",
          a: "Hayır. Yalnız kullanım sayaçları, model adı, zaman damgası ve klasör adı okunur; istem/yanıt metinleri ayrıştırılmaz. Abonelik limitleri varsayılan kapalıdır; açarsan yalnız resmi kullanım uç noktasına (api.anthropic.com / chatgpt.com) salt okunur sorgu atar, token yenilemez.",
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
      body: "Reads local logs of Claude Code, Codex, Antigravity and Gemini CLI to show API list-price equivalent, token totals and active time right in your menu bar.",
      ctaByOS: {
        macos: "Download for macOS (.dmg)",
        windows: "Download for Windows (.exe)",
        linux: "Download for Linux (.deb)",
      },
      secondaryCta: "Try the live tour",
      meta: `v${v} · MIT open source · No account or API key required`,
      productAlt: "UsageAI Bar menu bar panel",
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
          name: "Periods & Chart",
          line: "Switch across today, week, month, year and all history; hover any stacked bar to inspect the day.",
          duration: 6200,
        },
        {
          id: "live",
          name: "Live Session & Bit",
          line: "While any AI tool works, 12×12 pixel Bit walks in the menu bar and hops when a turn finishes — 0% CPU idle.",
          duration: 6400,
        },
        {
          id: "details",
          name: "Tool Details & Projects",
          line: "Click a tool row for input, output, cache breakdown, top model and the period's most expensive project folders.",
          duration: 6600,
        },
        {
          id: "quotas",
          name: "Subscription Limits",
          line: "Optional: 5-hour and weekly plan quotas for Claude, Codex and Antigravity with live reset countdowns.",
          duration: 6400,
        },
        {
          id: "money",
          name: "Currency & Budget",
          line: "Instant USD, EUR and TRY conversion via daily ECB rates, daily budget alert chips and plan value multiples.",
          duration: 6400,
        },
        {
          id: "settings",
          name: "Settings & Updates",
          line: "Simple by default: toggle extra sections, pick your tray character and check GitHub Releases in one click.",
          duration: 6800,
        },
      ],
    },
    features: {
      eyebrow: "02 — Features",
      headingBefore: "Quiet panel, ",
      headingAccent: "exact",
      headingAfter: " meter.",
      sub: "The default panel stays minimal on purpose. Details, projects, 30-day view and quotas are one switch each in Settings.",
      items: [
        {
          icon: "layers",
          title: "Four tools, one meter",
          body: "Automatically finds Claude Code, Codex (.jsonl and .jsonl.zst), Google Antigravity (SQLite/protobuf) and Gemini CLI on disk.",
          tag: "Local logs",
        },
        {
          icon: "coins",
          title: "Public API list pricing",
          body: "92 models with input, output, 5-minute & 1-hour cache writes, cache reads and long-context tiers; daily models.dev refresh.",
          tag: "USD · EUR · TRY",
        },
        {
          icon: "clock",
          title: "Active time & lasting ledger",
          body: "Counts active minutes (pauses up to 5 min included) and saves daily totals in ledger.gob so history survives log pruning.",
          tag: "Persistent ledger",
        },
        {
          icon: "gauge",
          title: "Quotas, budgets & plan value",
          body: "Opt-in Claude, Codex and Antigravity limit bars, 80% / 100% budget alerts and how many times your plan paid for itself.",
          tag: "Opt-in",
        },
        {
          icon: "bot",
          title: "Zero-CPU idle mascot",
          body: "Watches log growth with no hooks installed. Bit, Orbit or Bars animate only while a tool works; timer stops when idle.",
          tag: "Bit · Orbit · Bars",
        },
        {
          icon: "refresh",
          title: "Manual updates & export",
          body: "Click-only GitHub Releases update check in Settings, CSV/JSON export, shareable PNG card and ⌥⌘U panel hotkey.",
          tag: "New · v0.3",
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
          rule: "No silent uploads; price and FX downloads can be turned off.",
          why: "Subscription limits are off by default; update checks run only when you click.",
        },
        {
          rule: "macOS, Linux and Windows share one Go core (usageai-core).",
          why: "The same log file produces the exact same number on all three platforms.",
        },
      ],
    },
    download: {
      eyebrow: "04 — Download",
      headingBefore: "Three systems, ",
      headingAccent: "one core.",
      headingAfter: "",
      sub: "Installers come directly from GitHub Releases. Every package also ships the standalone usageai-core CLI.",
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
          files: [{ label: `Download DMG (v${v})`, file: `UsageAI-Bar-${v}.dmg`, primary: true }],
          tip: "Ad-hoc signed: right-click → Open on first launch, or run xattr -dr com.apple.quarantine \"/Applications/UsageAI Bar.app\".",
        },
        {
          id: "windows",
          name: "Windows 11",
          req: "Windows 11 · Uses built-in WebView2, no admin rights required",
          files: [
            { label: "x64 Installer (.exe)", file: `UsageAI-Bar-${v}-windows-amd64-setup.exe`, primary: true },
            { label: "ARM64 Installer", file: `UsageAI-Bar-${v}-windows-arm64-setup.exe` },
            { label: "Portable x64 (.zip)", file: `UsageAI-Bar-${v}-windows-amd64.zip` },
          ],
          tip: "Unsigned installer triggers SmartScreen once: click More info → Run anyway. Installs per-user into LocalAppData.",
        },
        {
          id: "linux",
          name: "Linux",
          req: "Ubuntu 24.04+ (GTK 4 / libadwaita) & Arch Linux",
          files: [
            { label: "Ubuntu amd64 (.deb)", file: `usageai-bar_${v}_amd64.deb`, primary: true },
            { label: "Ubuntu arm64 (.deb)", file: `usageai-bar_${v}_arm64.deb` },
            { label: "Arch PKGBUILD", file: "PKGBUILD" },
          ],
          tip: "Install: sudo apt install ./usageai-bar_*.deb · Arch: makepkg -si. Tray works with Ubuntu AppIndicator or KDE Plasma.",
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
          a: "Subscriptions hide real consumption. UsageAI Bar prices each request at the model's public API rate (prefixed with ~). Enter your monthly fees in Settings to see how many times your plan paid for itself.",
        },
        {
          q: "Does it read my prompts, code or credentials?",
          a: "No. Only token counters, model ids, timestamps and folder names are read. Subscription limits are off by default; if enabled, stored sign-ins are read-only and sent only to api.anthropic.com or chatgpt.com without refreshing tokens.",
        },
        {
          q: "What happens if old log files are deleted?",
          a: "Your daily totals and active minute bitmaps survive in ledger.gob, so history stays intact even after Claude Code or Codex prunes old sessions.",
        },
        {
          q: "Why does macOS Gatekeeper or Windows SmartScreen ask on first launch?",
          a: "UsageAI Bar is free, independent open-source software and does not yet carry a paid Developer ID or Authenticode certificate. Full source and SHA256SUMS are published on GitHub.",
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
