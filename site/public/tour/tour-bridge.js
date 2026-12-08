// Bridges Burnrate's real HTML/CSS/JS frontend with the interactive website tour stage.
(() => {
  const params = new URLSearchParams(window.location.search);
  let lang = params.get("lang") === "en" ? "en" : "tr";
  let currentOS = ["macos", "windows", "linux"].includes(params.get("os")) ? params.get("os") : "macos";
  document.body.dataset.os = currentOS;

  // Generate 30 days of realistic multi-tool demo usage ending today
  const today = new Date();
  const iso = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
  const shift = (days) => new Date(today.getFullYear(), today.getMonth(), today.getDate() + days);

  const daily = [];
  const pattern = [0.6, 1.1, 0.85, 1.4, 0.95, 0.35, 0.5, 1.25, 1.55, 0.9, 1.15, 0.7, 0.45, 1.35];
  for (let i = -29; i <= 0; i++) {
    const d = shift(i);
    const k = pattern[(i + 30) % pattern.length];
    const claude = Number((4.8 * k).toFixed(2));
    const antigravity = Number((1.45 * k).toFixed(2));
    const codex = Number((0.42 * k).toFixed(2));
    const gemini = Number((0.28 * k).toFixed(2));
    daily.push({
      date: iso(d),
      providers: {
        claude: { cost: claude, tokens: Math.round(claude * 1_620_000), active_s: Math.round(claude * 960) },
        antigravity: { cost: antigravity, tokens: Math.round(antigravity * 1_950_000), active_s: Math.round(antigravity * 720) },
        codex: { cost: codex, tokens: Math.round(codex * 1_400_000), active_s: Math.round(codex * 600) },
        gemini: { cost: gemini, tokens: Math.round(gemini * 2_200_000), active_s: Math.round(gemini * 450) },
      },
    });
  }

  function makePeriod(startDate, scale, sessions) {
    const c = Number((4.95 * scale).toFixed(2));
    const a = Number((1.32 * scale).toFixed(2));
    const x = Number((0.36 * scale).toFixed(2));
    const g = Number((0.16 * scale).toFixed(2));
    const cost = Number((c + a + x + g).toFixed(2));
    const tok = (v, mult) => Math.round(v * mult);
    const pt = (id, cst, mult, top, act) => {
      const total = tok(cst, mult);
      const cacheRead = Math.round(total * 0.74);
      const cacheWrite = Math.round(total * 0.14);
      const input = Math.round(total * 0.07);
      const output = total - cacheRead - cacheWrite - input;
      return {
        id,
        cost: cst,
        unpriced_tokens: 0,
        tokens: { input, output, cache_read: cacheRead, cache_write: cacheWrite, reasoning: Math.round(output * 0.3), total },
        active_s: Math.round(act),
        sessions: Math.max(1, Math.round((cst / cost) * sessions)),
        share: cst / cost,
        top_model: top,
      };
    };
    const byProvider = [
      pt("claude", c, 1_620_000, "claude-opus-5-5", 3400 * scale),
      pt("antigravity", a, 1_950_000, "gemini-4-neon", 1250 * scale),
      pt("codex", x, 1_400_000, "gpt-6-luna", 680 * scale),
      pt("gemini", g, 2_200_000, "gemini-3.8-flash", 420 * scale),
    ];
    const totalTokens = byProvider.reduce((s, p) => s + p.tokens.total, 0);
    return {
      start: startDate,
      cost,
      unpriced_tokens: 0,
      tokens: {
        input: Math.round(totalTokens * 0.07),
        output: Math.round(totalTokens * 0.05),
        cache_read: Math.round(totalTokens * 0.74),
        cache_write: Math.round(totalTokens * 0.14),
        reasoning: Math.round(totalTokens * 0.015),
        total: totalTokens,
      },
      active_s: Math.round(4320 * scale),
      sessions,
      by_provider: byProvider,
      by_project: [
        { name: "Burnrate", cost: Number((cost * 0.41).toFixed(2)), unpriced_tokens: 0, tokens: Math.round(totalTokens * 0.42), providers: ["claude", "antigravity"] },
        { name: "Perde", cost: Number((cost * 0.27).toFixed(2)), unpriced_tokens: 0, tokens: Math.round(totalTokens * 0.26), providers: ["claude", "codex"] },
        { name: "SubSense", cost: Number((cost * 0.19).toFixed(2)), unpriced_tokens: 0, tokens: Math.round(totalTokens * 0.18), providers: ["claude", "gemini"] },
        { name: "Neural-Vault", cost: Number((cost * 0.13).toFixed(2)), unpriced_tokens: 0, tokens: Math.round(totalTokens * 0.14), providers: ["claude"] },
      ],
    };
  }

  // As the core does: the month's cost at its pace so far, carried to the month's end (from day 3).
  function withForecast(p) {
    const start = new Date(today.getFullYear(), today.getMonth(), 1);
    const end = new Date(today.getFullYear(), today.getMonth() + 1, 1);
    const elapsed = today - start;
    const pace = elapsed >= 2 * 86_400_000 ? elapsed : 2 * 86_400_000; // the tour always shows one
    return { ...p, forecast: Number((p.cost * (end - start) / pace).toFixed(2)) };
  }

  const snapshot = {
    type: "snapshot",
    v: 1,
    generated_at: today.toISOString(),
    currency: "USD",
    scan: { state: "ready", progress: 1 },
    periods: {
      today: makePeriod(iso(today), 1.0, 9),
      week: makePeriod(iso(shift(-((today.getDay() + 6) % 7))), 3.7, 34),
      month: withForecast(makePeriod(iso(new Date(today.getFullYear(), today.getMonth(), 1)), 14.2, 118)),
      last30: makePeriod(iso(shift(-29)), 26.8, 214),
      year: makePeriod(`${today.getFullYear()}-01-01`, 92.4, 712),
      all: makePeriod(null, 114.6, 896),
    },
    daily,
    coverage: {
      unpriced_models: [],
      sources: { claude: "ok", codex: "ok", antigravity: "ok", gemini: "ok" },
      files: { claude: 835, codex: 68, antigravity: 194, gemini: 12 },
      skipped: { claude: 0, codex: 0, antigravity: 0, gemini: 0 },
    },
    fx: { date: iso(today), rates: { EUR: 0.923, TRY: 50.88 } },
  };

  const quota = {
    type: "quota",
    fetched_at: today.toISOString(),
    providers: [
      {
        id: "claude",
        state: "ok",
        plan: "max",
        windows: [
          { id: "session", label: "5-hour session", used_percent: 24, resets_at: new Date(Date.now() + 2.4 * 3600e3).toISOString() },
          { id: "weekly", label: "Week", used_percent: 68, resets_at: new Date(Date.now() + 3.6 * 86400e3).toISOString() },
        ],
      },
      {
        id: "codex",
        state: "ok",
        plan: "plus",
        windows: [
          { id: "session", label: "5-hour session", used_percent: 16, resets_at: new Date(Date.now() + 3.1 * 3600e3).toISOString() },
          { id: "weekly", label: "Week", used_percent: 41, resets_at: new Date(Date.now() + 4.1 * 86400e3).toISOString() },
        ],
      },
      {
        id: "antigravity",
        state: "ok",
        windows: [
          { id: "gemini-5h", label: "Gemini, 5 hours", used_percent: 32, resets_at: new Date(Date.now() + 1.8 * 3600e3).toISOString() },
        ],
      },
    ],
  };

  let prefs = {
    tray_text: "today_cost",
    default_period: "week",
    character: "bit",
    sound: "long_turns",
    disabled: [],
    refresh_prices: true,
    subscriptions: { claude: 100, codex: 20, antigravity: 20 },
    language: lang,
    launch_at_login: true,
    currency: "USD",
    fetch_rates: true,
    manual_rates: {},
    daily_budget: 8.5,
    monthly_budget: 0,
    show_provider_details: false,
    show_projects: false,
    show_last30: false,
    show_coverage: false,
    show_quotas: false,
  };

  let working = true;
  let hopAt = 0;

  function activeSessions() {
    const ago = (s) => new Date(Date.now() - s * 1000).toISOString();
    const waiting = {
      provider: "codex",
      project: "PriceSpawn",
      state: "idle",
      started_at: ago(1500),
      last_event_at: ago(240),
    };
    if (!working) return [waiting];
    return [
      {
        provider: "claude",
        project: "Burnrate",
        state: "working",
        started_at: ago(420),
        last_event_at: ago(2),
        branch: "main",
        client: "cli",
      },
      waiting,
    ];
  }

  function makeState() {
    return {
      snapshot,
      quota: prefs.show_quotas ? quota : null,
      sessions: activeSessions(),
      problems: {},
      prefs: { ...prefs },
      updated: new Date().toISOString(),
      version: "0.3.0",
      language: prefs.language === "system" ? lang : prefs.language,
    };
  }

  // Pixel Bit animation on all 3 OS tray canvases
  const BIT_GRID = [
    "......1.....",
    "......#.....",
    "...######...",
    "..########..",
    "..##o##o##..",
    "..########..",
    "...######...",
    "..#.1234.#..",
    "..#......#..",
    "...######...",
    "...#....#...",
    "..##....##..",
  ];
  const PAL = { "#": "#f5ede3", o: "#181412", "1": "#d97757", "2": "#7a8cff", "3": "#5fbf7a", "4": "#6ba8ff" };
  const canvases = ["bit-mac", "bit-linux", "bit-win"].map((id) => document.getElementById(id));
  const reducedMotionQuery = window.matchMedia("(prefers-reduced-motion: reduce)");
  let bitRaf = 0;

  function scheduleBit() {
    if (!bitRaf) bitRaf = requestAnimationFrame(drawBit);
  }

  function drawBit(now) {
    bitRaf = 0;
    const hopElapsed = now - hopAt;
    const hopping = hopElapsed < 600;
    const hop = hopping ? Math.sin((hopElapsed / 600) * Math.PI) * 5 : 0;
    const step = working ? Math.floor((now / 200) % 4) : 0;
    const bob = working ? (step % 2 === 1 ? -1.5 : 0) : 0;

    for (const c of canvases) {
      if (!c) continue;
      const ctx = c.getContext("2d");
      ctx.clearRect(0, 0, 32, 32);
      const cell = 2;
      const ox = 4;
      const oy = Math.round(5 + bob - hop);
      for (let r = 0; r < BIT_GRID.length; r++) {
        for (let col = 0; col < 12; col++) {
          let ch = BIT_GRID[r][col];
          if (ch === ".") continue;
          if (r === 0 && working && step % 2 === 0) ch = "#";
          let dx = 0;
          if (r >= 10 && working) {
            if (col < 6 && step === 1) dx = -1;
            if (col >= 6 && step === 3) dx = 1;
          }
          ctx.fillStyle = PAL[ch];
          ctx.fillRect(ox + (col + dx) * cell, oy + r * cell, cell, cell);
        }
      }
    }
    if ((working || hopping) && !reducedMotionQuery.matches) {
      scheduleBit();
    }
  }
  scheduleBit();

  function updateTrayLabel() {
    const cur = prefs.currency;
    const rate = cur === "TRY" ? 50.88 : cur === "EUR" ? 0.923 : 1;
    const sym = cur === "TRY" ? "₺" : cur === "EUR" ? "€" : "$";
    const cost = (snapshot.periods.today.cost * rate).toFixed(2);
    const label = cur === "TRY" ? `${sym}${cost.replace(".", ",")}` : `${sym}${cost}`;
    const macEl = document.getElementById("mac-tray-text");
    const linEl = document.getElementById("linux-tray-text");
    if (macEl) macEl.textContent = label;
    if (linEl) linEl.textContent = label;
  }

  function updateSimButtons() {
    const isTr = (prefs.language === "system" ? lang : prefs.language) === "tr";
    const workBtn = document.getElementById("btn-sim-work");
    const hopBtn = document.getElementById("btn-sim-hop");
    const actEl = document.getElementById("linux-activities");
    if (workBtn) {
      workBtn.textContent = working
        ? isTr ? "● AI çalışıyor (durdur)" : "● AI working (pause)"
        : isTr ? "○ AI boşta (çalıştır)" : "○ AI idle (simulate)";
      workBtn.classList.toggle("active", working);
    }
    if (hopBtn) {
      hopBtn.textContent = isTr ? "Tur bitir (Bit zıplasın)" : "Finish turn (Bit hop)";
    }
    if (actEl) actEl.textContent = isTr ? "Etkinlikler" : "Activities";
  }

  // Hook into app.js via window.__BURNRATE_MOCK__
  window.__BURNRATE_MOCK__ = {
    State: () => makeState(),
    SavePrefs: (next) => {
      prefs = { ...prefs, ...next };
      updateTrayLabel();
      updateSimButtons();
      return makeState();
    },
    Refresh: () => makeState(),
    CheckUpdate: () =>
      new Promise((resolve) => {
        setTimeout(() => resolve({ state: "up_to_date", version: "0.3.0" }), 550);
      }),
    OpenURL: () => {},
    Export: () => "",
    Hide: () => {},
    Quit: () => {},
  };

  function pushLiveState() {
    updateTrayLabel();
    updateSimButtons();
    // Trigger a soft re-render via clicking current period or calling SavePrefs if panel is mounted
    window.dispatchEvent(new CustomEvent("burnrate:tour-sync", { detail: makeState() }));
  }

  document.getElementById("btn-sim-work")?.addEventListener("click", () => {
    working = !working;
    notifyInteract();
    applyChapterState();
    scheduleBit();
  });

  document.getElementById("btn-sim-hop")?.addEventListener("click", () => {
    hopAt = performance.now();
    notifyInteract();
    scheduleBit();
  });

  function notifyInteract() {
    window.parent.postMessage({ burnrateTour: 1, interact: 1 }, window.location.origin);
  }

  document.getElementById("app-shell")?.addEventListener("pointerdown", notifyInteract);

  // Chapter choreography called by parent page
  function applyChapter(chapter) {
    const backBtn = document.querySelector("#settings .s-head button");
    const gearBtn = document.querySelector('#panel .footer button[title="Ayarlar"], #panel .footer button[title="Settings"]');

    if (chapter !== "settings" && backBtn && !document.getElementById("settings")?.classList.contains("right")) {
      backBtn.click();
    }

    if (chapter === "overview") {
      prefs.currency = "USD";
      prefs.show_provider_details = false;
      prefs.show_projects = false;
      prefs.show_quotas = false;
      prefs.show_last30 = false;
      prefs.show_coverage = false;
      working = false;
      syncAndClickPeriod(1); // Week
    } else if (chapter === "live") {
      prefs.currency = "USD";
      prefs.show_provider_details = false;
      prefs.show_projects = false;
      prefs.show_quotas = false;
      working = true;
      hopAt = performance.now();
      syncAndClickPeriod(0); // Today
    } else if (chapter === "details") {
      prefs.currency = "USD";
      prefs.show_provider_details = true;
      prefs.show_projects = true;
      prefs.show_quotas = false;
      prefs.show_coverage = true;
      working = true;
      syncAndClickPeriod(1);
      setTimeout(() => {
        const firstTool = document.querySelector("#panel .row.clickable");
        if (firstTool && !firstTool.parentElement?.classList.contains("open")) firstTool.click();
      }, 120);
    } else if (chapter === "quotas") {
      prefs.currency = "USD";
      prefs.show_provider_details = false;
      prefs.show_projects = false;
      prefs.show_quotas = true;
      prefs.show_coverage = false;
      working = true;
      syncAndClickPeriod(0);
    } else if (chapter === "money") {
      prefs.currency = lang === "tr" ? "TRY" : "EUR";
      prefs.show_provider_details = false;
      prefs.show_projects = false;
      prefs.show_quotas = false;
      prefs.daily_budget = 8.0;
      working = true;
      syncAndClickPeriod(0);
    } else if (chapter === "settings") {
      prefs.currency = "USD";
      working = false;
      syncAndClickPeriod(1);
      setTimeout(() => {
        const btn = document.querySelector('#panel .footer button[title="Ayarlar"], #panel .footer button[title="Settings"]');
        if (btn && document.getElementById("settings")?.classList.contains("right")) btn.click();
        setTimeout(() => {
          const settingsView = document.getElementById("settings");
          if (settingsView) settingsView.scrollTo({ top: settingsView.scrollHeight, behavior: "smooth" });
        }, 300);
      }, 80);
    }
    updateTrayLabel();
    updateSimButtons();
    scheduleBit();
  }

  function applyChapterState() {
    // Re-sync app.js by dispatching a synthetic SavePrefs update if available
    if (window.__BURNRATE_APPLY__) {
      window.__BURNRATE_APPLY__(makeState());
    }
    updateTrayLabel();
    updateSimButtons();
    scheduleBit();
  }

  function syncAndClickPeriod(index) {
    applyChapterState();
    setTimeout(() => {
      const btns = document.querySelectorAll("#panel .picker button");
      if (btns[index]) btns[index].click();
    }, 30);
  }

  window.addEventListener("message", (e) => {
    if (e.origin !== window.location.origin || (!e.data?.burnrateTour && !e.data?.appTour)) return;
    if (e.data.os) {
      currentOS = e.data.os;
      document.body.dataset.os = currentOS;
    }
    if (e.data.lang && (e.data.lang === "tr" || e.data.lang === "en")) {
      lang = e.data.lang;
      prefs.language = lang;
      applyChapterState();
    }
    if (e.data.chapter) {
      applyChapter(e.data.chapter);
    }
  });

  updateTrayLabel();
  updateSimButtons();

  // Announce readiness once app.js finishes its initial render
  window.addEventListener("load", () => {
    setTimeout(() => {
      window.parent.postMessage({ burnrateTour: 1, ready: 1 }, window.location.origin);
    }, 120);
  });
})();
