// Bridges Burnrate's real HTML/CSS/JS frontend (synced from windows/frontend) with the website's
// interactive tour: believable demo data, the Claude character in each OS's tray, and the chapters
// the parent page asks for.
(() => {
  const params = new URLSearchParams(window.location.search);
  let lang = params.get("lang") === "en" ? "en" : "tr";
  let currentOS = ["macos", "windows", "linux"].includes(params.get("os")) ? params.get("os") : "macos";
  document.body.dataset.os = currentOS;

  // --- Demo data: 60 days ending today -----------------------------------------------------
  const H = 3600e3, D = 24 * H, now = Date.now();
  const at = (ms) => new Date(now + ms).toISOString();
  const ymd = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;
  const today = new Date(now);
  let seed = 11;
  const rnd = () => (seed = (seed * 16807) % 2147483647) / 2147483647;

  const daily = [];
  for (let i = 59; i >= 0; i--) {
    const d = new Date(now - i * D);
    const weekend = d.getDay() === 0 || d.getDay() === 6;
    const c = weekend ? rnd() * 3 : 6 + rnd() * 9;
    const x = weekend ? 0 : rnd() * 2.4;
    const a = rnd() < 0.55 ? rnd() * 2.2 : 0;
    daily.push({ date: ymd(d), providers: {
      claude: { cost: +c.toFixed(2), tokens: Math.round(c * 1.15e6), active_s: Math.round(c * 900) },
      codex: { cost: +x.toFixed(2), tokens: Math.round(x * 9e5), active_s: Math.round(x * 600) },
      antigravity: { cost: +a.toFixed(2), tokens: Math.round(a * 1.6e6), active_s: Math.round(a * 700) },
    } });
  }
  const tok = (n) => ({ input: Math.round(n * 0.07), output: Math.round(n * 0.05), cache_read: Math.round(n * 0.74), cache_write: Math.round(n * 0.14), reasoning: 0, total: n });
  const TOP = { claude: "claude-opus-5-5", codex: "gpt-6-codex", antigravity: "gemini-4-pro" };
  function period(days, start, sessions) {
    const by = {};
    for (const d of daily.slice(-days)) for (const [id, v] of Object.entries(d.providers)) {
      const b = (by[id] ||= { id, cost: 0, tokens: 0, active: 0 });
      b.cost += v.cost; b.tokens += v.tokens; b.active += v.active_s;
    }
    const list = Object.values(by).filter((b) => b.tokens > 0).sort((a, b) => b.cost - a.cost);
    const cost = list.reduce((s, b) => s + b.cost, 0);
    const total = list.reduce((s, b) => s + b.tokens, 0);
    return {
      start, cost, unpriced_tokens: 0, tokens: tok(total), active_s: list.reduce((s, b) => s + b.active, 0), sessions,
      by_provider: list.map((b) => ({ id: b.id, cost: b.cost, unpriced_tokens: 0, tokens: tok(b.tokens), active_s: b.active, sessions: Math.max(1, Math.round(sessions * b.cost / (cost || 1))), share: cost ? b.cost / cost : 0, top_model: TOP[b.id] })),
      by_project: [
        { name: "Burnrate", cost: cost * 0.44, unpriced_tokens: 0, tokens: Math.round(total * 0.45), providers: ["claude", "codex"] },
        { name: "Perde", cost: cost * 0.26, unpriced_tokens: 0, tokens: Math.round(total * 0.24), providers: ["claude"] },
        { name: "PriceSpawn", cost: cost * 0.18, unpriced_tokens: 0, tokens: Math.round(total * 0.19), providers: ["codex", "antigravity"] },
        { name: "~", cost: cost * 0.12, unpriced_tokens: 0, tokens: Math.round(total * 0.12), providers: ["antigravity"] },
      ],
    };
  }
  const weekDays = ((today.getDay() + 6) % 7) + 1;
  const month = period(today.getDate(), ymd(new Date(today.getFullYear(), today.getMonth(), 1)), today.getDate() * 6);
  month.forecast = (month.cost / Math.max(today.getDate(), 2)) * new Date(today.getFullYear(), today.getMonth() + 1, 0).getDate();
  const spend = (cost, tokens, startH, endH) => ({ start: at(startH * H), end: at(endH * H), cost, tokens, unpriced_tokens: 0 });

  const snapshot = {
    type: "snapshot", v: 1, generated_at: at(0), currency: "USD", scan: { state: "ready", progress: 1 },
    periods: {
      today: period(1, ymd(today), 7), week: period(weekDays, null, weekDays * 6), month,
      last30: period(30, null, 180), year: period(60, `${today.getFullYear()}-01-01`, 360), all: period(60, null, 360),
    },
    daily,
    coverage: { unpriced_models: [], sources: { claude: "ok", codex: "ok", antigravity: "ok", gemini: "missing", copilot: "missing" }, files: { claude: 835, codex: 68, antigravity: 194, gemini: 0, copilot: 0 }, skipped: {} },
    fx: { date: ymd(today), rates: { EUR: 0.923, TRY: 50.88 } },
    limits: [
      { id: "claude", source: "statusline", observed_at: at(-60e3), windows: [
        { id: "session", label: "5 hours", minutes: 300, used_percent: 58, resets_at: at(1.7 * H), confidence: "measured",
          pace: { projected_percent: 97, risk: "at_risk", exhausts_at: at(1.4 * H) },
          spend: [spend(9.4, 11e6, -3.3, 1.7), spend(7.1, 8e6, -8.3, -3.3), spend(1.9, 2e6, -13.3, -8.3), spend(5.2, 6e6, -18.3, -13.3)] },
        { id: "weekly", label: "7 days", minutes: 10080, used_percent: 41, resets_at: at(3.4 * D), confidence: "measured", pace: { projected_percent: 74, risk: "healthy", exhausts_at: null } }] },
      { id: "codex", source: "logs", plan: "plus", observed_at: at(-2 * H), windows: [
        { id: "session", label: "5 hours", minutes: 300, used_percent: 14, resets_at: at(3 * H), confidence: "measured" },
        { id: "weekly", label: "7 days", minutes: 10080, used_percent: 36, resets_at: at(4.4 * D), confidence: "measured" }] },
      { id: "antigravity", source: "logs", observed_at: at(-4 * H), windows: [
        { id: "model:gemini-4-pro", label: "gemini-4-pro", used_percent: 100, resets_at: at(2.1 * H), confidence: "measured" }] },
    ],
    burst: { provider: "claude", since: at(-H), tokens: 2.4e6, cost: 3.62, unpriced_tokens: 0, factor: 6.5 },
    recent_sessions: [
      { provider: "claude", project: "Burnrate", model: "claude-opus-5-5", started_at: at(-3 * H), last_at: at(-2 * 60e3), tokens: 11e6, cost: 9.4, unpriced_tokens: 0 },
      { provider: "codex", project: "PriceSpawn", model: "gpt-6-codex", started_at: at(-6 * H), last_at: at(-4 * H), tokens: 3e6, cost: 1.9, unpriced_tokens: 0 },
      { provider: "claude", project: "Perde", model: "claude-sonnet-5-5", started_at: at(-D), last_at: at(-20 * H), tokens: 6e6, cost: 4.1, unpriced_tokens: 0 },
      { provider: "antigravity", project: "~", model: "gemini-4-pro", started_at: at(-2 * D), last_at: at(-1.8 * D), tokens: 2e6, cost: 0.8, unpriced_tokens: 0 },
      { provider: "claude", project: "Orbitim", model: "claude-opus-5-5", started_at: at(-3 * D), last_at: at(-2.9 * D), tokens: 5e6, cost: 3.9, unpriced_tokens: 0 },
    ],
  };
  const docker = {
    type: "docker", read_at: at(0), state: "running", server_version: "29.0.0",
    containers: [{ state: "running" }, { state: "running" }, { state: "running" }, { state: "running" }, { state: "exited" }],
    projects: [{ name: "shop", containers: 2, running: 2, unhealthy: 1 }, { name: "burnrate-site", containers: 2, running: 2, unhealthy: 0 }, { name: "", containers: 1, running: 0, unhealthy: 0 }],
    disk: [],
  };

  const DEFAULT_PREFS = {
    tray_text: "today_cost", default_period: "today", character: "claude", show_working_text: true, show_working_timer: false, sound: "long_turns",
    disabled: [], refresh_prices: true, subscriptions: { claude: 100, codex: 20 }, language: lang, launch_at_login: true, currency: "USD",
    fetch_rates: true, manual_rates: {}, daily_budget: 15, monthly_budget: 0, show_last30: false, show_quotas: false,
    panel_order: ["cost", "limits", "tokens", "active", "spend", "tools", "projects", "sessions", "docker", "coverage"],
    hidden_tiles: ["projects", "docker", "coverage"], open_on_tool: false, limit_alerts: true, plans: {}, welcome_done: true,
  };
  let prefs = { ...DEFAULT_PREFS };
  let working = true;

  function sessions() {
    const ago = (s) => at(-s * 1000);
    const waiting = { provider: "codex", project: "PriceSpawn", state: "idle", started_at: ago(1500), last_event_at: ago(240) };
    if (!working) return [waiting];
    return [{ provider: "claude", project: "Burnrate", state: "working", started_at: ago(1500), last_event_at: ago(2), branch: "main", client: "cli" }, waiting];
  }

  const makeState = () => ({
    snapshot, quota: null, docker,
    statusline: { installed: true, settings: "~/.claude/settings.json", chained: false, other_command: false, reading_at: at(-60e3) },
    sessions: sessions(), problems: {}, prefs: structuredClone(prefs), updated: at(-15e3), version: "0.6.0",
    language: prefs.language === "system" ? lang : prefs.language,
  });

  // --- The Claude character in the tray: works while a tool works, sleeps otherwise ----------
  const CLIPS = { claude: { frames: 43, fps: 12, width: 181, height: 88 }, "claude-sleep": { frames: 43, fps: 12, width: 128, height: 88 } };
  const sheets = {};
  for (const id of Object.keys(CLIPS)) { sheets[id] = new Image(); sheets[id].src = `sprites/${id}.png`; }
  const canvases = ["char-mac", "char-linux", "char-win"].map((id) => document.getElementById(id)).filter(Boolean);
  const reduced = window.matchMedia("(prefers-reduced-motion: reduce)");
  let raf = 0;
  function drawCharacter(t) {
    raf = 0;
    const id = working ? "claude" : "claude-sleep";
    const clip = CLIPS[id], img = sheets[id];
    const frame = reduced.matches ? 0 : Math.floor((t / 1000) * clip.fps) % clip.frames;
    for (const c of canvases) {
      const ctx = c.getContext("2d");
      ctx.clearRect(0, 0, c.width, c.height);
      if (!img.complete || !img.naturalWidth) continue;
      const scale = c.height / clip.height, w = clip.width * scale;
      ctx.drawImage(img, frame * clip.width, 0, clip.width, clip.height, (c.width - w) / 2, 0, w, c.height);
    }
    if (!reduced.matches && !document.hidden) raf = requestAnimationFrame(drawCharacter);
  }
  const schedule = () => { if (!raf) raf = requestAnimationFrame(drawCharacter); };
  for (const img of Object.values(sheets)) img.addEventListener("load", schedule);
  document.addEventListener("visibilitychange", schedule);
  schedule();

  function trayLabel() {
    const cur = prefs.currency;
    const rate = cur === "TRY" ? 50.88 : cur === "EUR" ? 0.923 : 1;
    const sym = { USD: "$", EUR: "€", TRY: "₺" }[cur];
    let text = (snapshot.periods.today.cost * rate).toFixed(2);
    if ((prefs.language === "system" ? lang : prefs.language) === "tr") text = text.replace(".", ",");
    for (const id of ["mac-tray-text", "linux-tray-text"]) {
      const el = document.getElementById(id);
      if (el) el.textContent = `${sym}${text}`;
    }
  }

  function simButtons() {
    const tr = (prefs.language === "system" ? lang : prefs.language) === "tr";
    const work = document.getElementById("btn-sim-work");
    if (work) {
      work.textContent = working ? (tr ? "● AI çalışıyor (durdur)" : "● AI working (pause)") : (tr ? "○ AI boşta (çalıştır)" : "○ AI idle (start)");
      work.classList.toggle("active", working);
    }
    const act = document.getElementById("linux-activities");
    if (act) act.textContent = tr ? "Etkinlikler" : "Activities";
  }

  window.__BURNRATE_MOCK__ = {
    State: () => makeState(),
    SavePrefs: (next) => { prefs = { ...prefs, ...next }; trayLabel(); simButtons(); return makeState(); },
    Refresh: () => makeState(),
    CheckUpdate: () => new Promise((resolve) => setTimeout(() => resolve({ state: "up_to_date", version: "0.6.0" }), 550)),
    AllowStatusLine: () => null, UndoStatusLine: () => null, StatusLine: () => null,
    OpenURL: () => {}, Export: () => "", Hide: () => {}, Quit: () => {}, OpenSettings: () => {}, CloseSettings: () => {},
  };

  const push = () => { window.__BURNRATE_APPLY__?.(makeState()); trayLabel(); simButtons(); schedule(); };
  const notifyInteract = () => window.parent.postMessage({ burnrateTour: 1, interact: 1 }, window.location.origin);

  document.getElementById("btn-sim-work")?.addEventListener("click", () => { working = !working; notifyInteract(); push(); });
  document.getElementById("app-shell")?.addEventListener("pointerdown", notifyInteract);

  const click = (selector, delay = 40) => setTimeout(() => document.querySelector(selector)?.click(), delay);
  const inSettings = () => !document.getElementById("settings")?.classList.contains("right") && !document.getElementById("settings")?.hidden;

  // Chapter choreography, asked for by the parent page.
  function applyChapter(chapter) {
    if (chapter !== "settings" && inSettings()) document.querySelector("#settings .nav .back")?.click();
    prefs = { ...DEFAULT_PREFS, language: prefs.language };
    const panel = document.getElementById("panel");
    if (chapter === "overview") {
      working = false;
      push();
      click("#panel .tab:nth-child(1)");
      click("#panel .seg button:nth-of-type(2)", 120);
    } else if (chapter === "live") {
      working = true;
      push();
      click("#panel .tab:nth-child(1)");
      click("#panel .seg button:nth-of-type(1)", 120);
      setTimeout(() => panel?.scrollTo({ top: panel.scrollHeight, behavior: "smooth" }), 700);
    } else if (chapter === "details") {
      working = true;
      push();
      click("#panel .tab:nth-child(2)");
    } else if (chapter === "quotas") {
      working = true;
      prefs.hidden_tiles = ["projects", "coverage"];
      push();
      click("#panel .tab:nth-child(1)");
      setTimeout(() => panel?.querySelector(".limits")?.scrollIntoView({ behavior: "smooth", block: "start" }), 500);
    } else if (chapter === "money") {
      working = true;
      prefs.currency = lang === "tr" ? "TRY" : "EUR";
      prefs.hidden_tiles = ["coverage", "docker"];
      push();
      click("#panel .tab:nth-child(1)");
      click("#panel .seg button:nth-of-type(3)", 120);
    } else if (chapter === "settings") {
      working = false;
      push();
      setTimeout(() => {
        if (!inSettings()) document.querySelector("#panel .footer .ibtn:nth-of-type(2)")?.click();
        setTimeout(() => [...document.querySelectorAll("#settings .nav button")].find((b) => /Düzen|Layout/.test(b.textContent))?.click(), 260);
      }, 80);
    }
  }

  window.addEventListener("message", (e) => {
    if (e.origin !== window.location.origin || (!e.data?.burnrateTour && !e.data?.appTour)) return;
    if (e.data.os) { currentOS = e.data.os; document.body.dataset.os = currentOS; }
    if (e.data.lang === "tr" || e.data.lang === "en") {
      lang = e.data.lang;
      prefs.language = lang;
      push();
    }
    if (e.data.chapter) applyChapter(e.data.chapter);
  });

  // The Windows taskbar clock shows the visitor's own time and date.
  function clock() {
    const d = new Date();
    const time = document.getElementById("win-time");
    const date = document.getElementById("win-date");
    if (time) time.textContent = d.toLocaleTimeString(lang === "tr" ? "tr-TR" : "en-US", { hour: "2-digit", minute: "2-digit" });
    if (date) date.textContent = d.toLocaleDateString(lang === "tr" ? "tr-TR" : "en-US");
    const locale = lang === "tr" ? "tr-TR" : "en-US";
    const hm = d.toLocaleTimeString(locale, { hour: "2-digit", minute: "2-digit" });
    const mac = document.getElementById("mac-clock");
    const gnome = document.getElementById("linux-clock");
    if (mac) mac.textContent = `${d.toLocaleDateString(locale, { weekday: "short" })} ${hm}`;
    if (gnome) gnome.textContent = `${d.toLocaleDateString(locale, { day: "numeric", month: "short" })} ${hm}`;
  }
  clock();
  setInterval(clock, 30_000);

  trayLabel();
  simButtons();
  window.addEventListener("load", () => setTimeout(() => window.parent.postMessage({ burnrateTour: 1, ready: 1 }, window.location.origin), 120));
})();
