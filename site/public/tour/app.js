// The panel and the Settings window, in the macOS app's DotTiles design, drawn from the state the
// Go side pushes: the core's snapshot (totals, limits, recent sessions), live sessions, the live
// quota, Docker, Claude's status line and the preferences. One file serves both windows: the
// Settings window loads it with ?window=settings.

const reduceMotion = matchMedia("(prefers-reduced-motion: reduce)");

let rt = null;
const mock = window.__BURNRATE_MOCK__;
if (!mock) {
  try { rt = await import("/wails/runtime.js"); } catch { rt = null; }
}

const call = (name, ...args) => rt ? rt.Call.ByName(`main.App.${name}`, ...args) : Promise.resolve(mock?.[name]?.(...args));

const params = new URLSearchParams(location.search);
const settingsWindow = params.get("window") === "settings";

let dict = {};
try { dict = await (await fetch("tr.json")).json(); } catch { dict = {}; }

let S = null;              // the latest State
let lang = "en";
let period = null;         // the period Overview shows
let view = settingsWindow ? "settings" : "panel";
let tab = "overview";      // the panel tab: overview or a tool
let page = params.get("page") || "general"; // the Settings page
let welcomeStep = 0;
let animateNext = true;    // tiles rise and bars grow on opening and on a new tab or period
let moreSessions = false;
let shownCost = null;
let updateState = { state: "idle" };

const $ = (id) => document.getElementById(id);
const t = (s, vars) => {
  let out = lang === "tr" && dict[s] ? dict[s] : s;
  for (const [k, v] of Object.entries(vars || {})) out = out.replaceAll(`{${k}}`, v);
  return out;
};

// --- Names and formatting -------------------------------------------------------------------

const SYMBOLS = { USD: "$", EUR: "€", TRY: "₺" };
const NAMES = { claude: "Claude", codex: "Codex", gemini: "Gemini CLI", antigravity: "Antigravity", copilot: "Copilot" };
const COLORS = { claude: "#ff8a5c", codex: "#9d8cff", antigravity: "#4fe3b8", gemini: "#6fb6ff", copilot: "#f2c14e" };
const ORDER = ["claude", "codex", "antigravity", "copilot", "gemini"];
const TOOL_TABS = ["claude", "codex", "antigravity"];
const PERIODS = { today: "Today", week: "Week", month: "Month", last30: "30d", year: "Year", all: "All" };
const WINDOW_NAMES = {
  session: "5-hour window", weekly: "Week", weekly_opus: "Week, Opus", weekly_sonnet: "Week, Sonnet", monthly: "Month",
  "gemini-5h": "Gemini, 5 hours", "gemini-weekly": "Gemini, week", "3p-5h": "Claude and GPT, 5 hours", "3p-weekly": "Claude and GPT, week",
};
const SHORT_WINDOWS = {
  session: "5 h", "gemini-5h": "5 h", "3p-5h": "5 h", weekly: "7 d", "gemini-weekly": "7 d", "3p-weekly": "7 d",
  weekly_opus: "Opus 7 d", weekly_sonnet: "Sonnet 7 d", monthly: "Month",
};
const TILE_NAMES = {
  cost: "Cost", limits: "Limits", tokens: "Tokens", active: "Active time", spend: "Spend", tools: "Tools",
  projects: "Projects", sessions: "Sessions", docker: "Docker", coverage: "Log coverage",
};
const TILE_ICONS = {
  cost: "coin", limits: "gauge", tokens: "hash", active: "clock", spend: "chart", tools: "stack",
  projects: "folder", sessions: "terminal", docker: "box", coverage: "doc",
};
const DEFAULT_ORDER = Object.keys(TILE_NAMES);
const DEFAULT_HIDDEN = ["projects", "docker", "coverage"];
const TABS = [
  ["general", "General"], ["panel", "Panel"], ["layout", "Layout"], ["limits", "Limits"],
  ["money", "Money"], ["tools", "Tools"], ["tray", "Tray"],
];
const PAGE_ICONS = { general: "gear", panel: "panel", layout: "grid", limits: "gauge", money: "coin", tools: "stack", tray: "tray" };

function currency() {
  const p = S.prefs;
  if (p.currency === "USD") return { code: "USD", rate: 1 };
  const manual = p.manual_rates?.[p.currency];
  if (manual > 0) return { code: p.currency, rate: manual };
  const rate = S.snapshot?.fx?.rates?.[p.currency];
  return rate > 0 ? { code: p.currency, rate } : { code: "USD", rate: 1 };
}

function money(usd, cur = currency()) {
  const v = usd * cur.rate;
  const digits = Math.abs(v) >= 1000 ? 0 : 2;
  let text = v.toLocaleString("en-US", { minimumFractionDigits: digits, maximumFractionDigits: digits });
  if (lang === "tr") text = text.replace(/[,.]/g, (c) => (c === "," ? "." : ","));
  return SYMBOLS[cur.code] + text;
}

const cost = (usd, unpriced) => usd === 0 && unpriced > 0 ? t("no price") : "~" + money(usd) + (unpriced > 0 ? "+" : "");

function tokens(n) {
  for (const [size, suffix] of [[1e9, "B"], [1e6, "M"], [1e3, "K"]]) {
    if (n >= size) {
      const x = n / size;
      let text = x >= 100 ? x.toFixed(0) : x.toFixed(1).replace(/\.0$/, "");
      if (lang === "tr") text = text.replace(".", ",");
      return text + suffix;
    }
  }
  return String(n);
}

function duration(seconds) {
  const h = Math.floor(seconds / 3600);
  const m = Math.floor((seconds % 3600) / 60);
  return h === 0 ? `${m}${t("m")}` : `${h}${t("h")} ${m}${t("m")}`;
}

const percent = (x) => lang === "tr" ? `%${Math.round(x)}` : `${Math.round(x)}%`;
const locale = () => (lang === "tr" ? "tr-TR" : "en-US");
const day = (iso) => new Date(`${iso}T12:00:00`);
const fmtDate = (d, opts) => new Intl.DateTimeFormat(locale(), opts).format(d);
const clock = (d) => fmtDate(d, { hour: "2-digit", minute: "2-digit" });
const projectName = (name) => !name || name === "~" ? t("Home folder") : name;

// A moment ahead, as the panel says it: "14:20", "tomorrow 09:00" or "Sat 18:45".
function when(iso) {
  const d = new Date(iso);
  const days = Math.round((new Date(d.toDateString()) - new Date(new Date().toDateString())) / 864e5);
  if (days <= 0) return clock(d);
  if (days === 1) return t("tomorrow {t}", { t: clock(d) });
  return `${fmtDate(d, { weekday: "short" })} ${clock(d)}`;
}

function resetText(iso) {
  const seconds = (new Date(iso) - Date.now()) / 1000;
  if (seconds <= 0) return t("resetting");
  if (seconds > 2 * 86400) return t("resets {day}", { day: when(iso) });
  return t("resets in {t}", { t: duration(Math.max(seconds, 60)) });
}

function ago(iso) {
  const minutes = Math.round((Date.now() - new Date(iso)) / 60000);
  return new Intl.RelativeTimeFormat(lang, { numeric: "auto", style: "short" })
    .format(minutes < 60 ? -minutes : minutes < 2880 ? -Math.round(minutes / 60) : -Math.round(minutes / 1440),
      minutes < 60 ? "minute" : minutes < 2880 ? "hour" : "day");
}

// --- DOM ------------------------------------------------------------------------------------

function h(tag, attrs, ...children) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs || {})) {
    if (v == null || v === false) continue;
    if (k === "class") el.className = v;
    else if (k === "style") el.style.cssText = v;
    else if (k.startsWith("on")) el.addEventListener(k.slice(2), v);
    else el.setAttribute(k, v === true ? "" : v);
  }
  for (const c of children.flat(Infinity)) {
    if (c == null || c === false) continue;
    el.append(c instanceof Node ? c : document.createTextNode(String(c)));
  }
  return el;
}

const ICONS = {
  stack: "M2 5l6-3 6 3-6 3zM2 8l6 3 6-3M2 11l6 3 6-3",
  folder: "M2 4.5h4l1.5 1.5H14v6.5H2z",
  gauge: "M3 11a5 5 0 1 1 10 0M8 11l2.5-3",
  card: "M2 4h12v8H2zM2 6.5h12",
  doc: "M4 2h5l3 3v9H4zM9 2v3h3",
  refresh: "M13 8a5 5 0 1 1-1.5-3.5M13 2.5v2.5h-2.5",
  gear: "M8 5.5a2.5 2.5 0 1 1 0 5 2.5 2.5 0 0 1 0-5zM8 1.5v2M8 12.5v2M1.5 8h2M12.5 8h2M3.4 3.4l1.4 1.4M11.2 11.2l1.4 1.4M3.4 12.6l1.4-1.4M11.2 4.8l1.4-1.4",
  more: "M3.5 8h.01M8 8h.01M12.5 8h.01",
  back: "M10 3L5 8l5 5",
  coin: "M8 2.5a5.5 5.5 0 1 0 0 11 5.5 5.5 0 0 0 0-11zM8 5v6M6.3 6.3h2.6a1.2 1.2 0 0 1 0 2.4H7.1a1.2 1.2 0 0 0 0 2.4h2.6",
  tray: "M2 10h3l1 2h4l1-2h3M2 10l2-6h8l2 6v3H2z",
  download: "M8 2.5v7.5M5 7.5L8 10.5l3-3M3 13h10",
  terminal: "M2 3h12v10H2zM4.5 6l2 2-2 2M8 10h3.5",
  clock: "M8 2.5a5.5 5.5 0 1 0 0 11 5.5 5.5 0 0 0 0-11zM8 5v3l2 1.5",
  chart: "M3 13V8M6.5 13V4M10 13V7M13.5 13V3",
  grid: "M2.5 2.5h4.5v4.5H2.5zM9 2.5h4.5v4.5H9zM2.5 9h4.5v4.5H2.5zM9 9h4.5v4.5H9z",
  hash: "M6 2.5L4.8 13.5M11.2 2.5L10 13.5M3 6h10.5M2.5 10H13",
  box: "M8 1.8l5.5 3v6.4L8 14.2l-5.5-3V4.8zM2.5 4.8L8 7.8l5.5-3M8 7.8v6.4",
  panel: "M2.5 2.5h11v11h-11zM2.5 6h11",
  globe: "M8 2a6 6 0 1 0 0 12A6 6 0 0 0 8 2zM2 8h12M8 2c1.8 1.6 2.6 3.6 2.6 6S9.8 12.4 8 14M8 2C6.2 3.6 5.4 5.6 5.4 8S6.2 12.4 8 14",
  bell: "M4 11V7a4 4 0 0 1 8 0v4l1.2 1.5H2.8zM6.5 14h3",
  power: "M8 2v5.5M4.5 4.2a5 5 0 1 0 7 0",
  speaker: "M2.5 6h2.5L8.5 3v10L5 10H2.5zM11 5.5a3.5 3.5 0 0 1 0 5",
  wave: "M2 8h2l1.5-4 3 8L10 8h4",
  eye: "M1.5 8S4 3.5 8 3.5 14.5 8 14.5 8 12 12.5 8 12.5 1.5 8 1.5 8zM8 6a2 2 0 1 0 0 4 2 2 0 0 0 0-4z",
  lock: "M4 7h8v6H4zM5.5 7V5a2.5 2.5 0 0 1 5 0v2",
  plug: "M6 2v3M10 2v3M4.5 5h7v3a3.5 3.5 0 0 1-7 0zM8 11.5V14",
  flame: "M8 14.5c-2.8 0-4.7-1.9-4.7-4.5 0-2.3 1.5-3.6 2.4-5 .4 1 .9 1.6 1.6 2C7.3 4.7 8.3 2.8 10 1.8c-.2 2 .8 3.2 1.8 4.4.9 1.1 1.9 2.3 1.9 4 0 2.5-2.2 4.3-5.7 4.3z",
};

function icon(name, size = 14) {
  const ns = "http://www.w3.org/2000/svg";
  const svg = document.createElementNS(ns, "svg");
  for (const [k, v] of Object.entries({ viewBox: "0 0 16 16", width: size, height: size, fill: "none", stroke: "currentColor",
    "stroke-width": name === "more" ? "2.6" : "1.4", "stroke-linecap": "round", "stroke-linejoin": "round", "aria-hidden": "true" })) {
    svg.setAttribute(k, v);
  }
  const path = document.createElementNS(ns, "path");
  path.setAttribute("d", ICONS[name]);
  svg.append(path);
  return svg;
}

// A tool's mark: its logo where one ships, its colour dot otherwise.
const mark = (id, size = 14) => TOOL_TABS.includes(id)
  ? h("img", { class: "logo", src: `logos/${id}.png`, alt: "", style: `width:${size}px;height:${size}px` })
  : h("i", { class: "dot", style: `--c:${COLORS[id] || "#999"}` });

const tile = (cls, ...children) => h("div", { class: `tile${cls ? ` ${cls}` : ""}` }, ...children);
const label = (text, trail, lead) => h("div", { class: "label" }, lead, h("span", null, text), trail != null ? h("span", { class: "trail" }, trail) : null);
const bar = (fraction, color, thick) => h("div", { class: `bar${thick ? " thick" : ""}` },
  h("i", { style: `--c:${color}`, "data-w": `${Math.max(2, Math.min(1, fraction) * 100)}%` }));

// --- Dot-matrix numerals: the macOS app's 7-row dot font -------------------------------------

const GLYPHS = {
  0: ["01110", "10001", "10011", "10101", "11001", "10001", "01110"],
  1: ["00100", "01100", "00100", "00100", "00100", "00100", "01110"],
  2: ["01110", "10001", "00001", "00010", "00100", "01000", "11111"],
  3: ["11110", "00001", "00001", "01110", "00001", "00001", "11110"],
  4: ["00010", "00110", "01010", "10010", "11111", "00010", "00010"],
  5: ["11111", "10000", "11110", "00001", "00001", "10001", "01110"],
  6: ["00110", "01000", "10000", "11110", "10001", "10001", "01110"],
  7: ["11111", "00001", "00010", "00100", "01000", "01000", "01000"],
  8: ["01110", "10001", "10001", "01110", "10001", "10001", "01110"],
  9: ["01110", "10001", "10001", "01111", "00001", "00010", "01100"],
  $: ["00100", "01111", "10100", "01110", "00101", "11110", "00100"],
  "€": ["00111", "01000", "11110", "01000", "11110", "01000", "00111"],
  "₺": ["01000", "01010", "01100", "11000", "01001", "01001", "00110"],
  "%": ["11001", "11010", "00010", "00100", "01000", "01011", "10011"],
  "-": ["000", "000", "000", "111", "000", "000", "000"],
  "~": ["00000", "00000", "01000", "10101", "00010", "00000", "00000"],
  "+": ["000", "000", "010", "111", "010", "000", "000"],
  ".": ["0", "0", "0", "0", "0", "0", "1"],
  ",": ["00", "00", "00", "00", "00", "01", "10"],
  ":": ["0", "0", "1", "0", "0", "1", "0"],
  h: ["10000", "10000", "10110", "11001", "10001", "10001", "10001"],
  m: ["00000", "00000", "11010", "10101", "10101", "10101", "10101"],
  s: ["00000", "00000", "01111", "10000", "01110", "00001", "11110"],
  d: ["00001", "00001", "01101", "10011", "10001", "10011", "01101"],
  K: ["10001", "10010", "10100", "11000", "10100", "10010", "10001"],
  M: ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
  B: ["11110", "10001", "10001", "11110", "10001", "10001", "11110"],
  " ": ["00", "00", "00", "00", "00", "00", "00"],
};
const glyph = (c) => GLYPHS[c] || GLYPHS[" "];

function dmSize(text, dot) {
  const gap = Math.max(1, Math.round(dot * 0.35));
  const cols = [...text].map((c) => glyph(c)[0].length);
  const width = cols.reduce((a, n) => a + n * dot + (n - 1) * gap, 0) + Math.round(dot * 1.2) * Math.max(0, cols.length - 1);
  return { width, height: 7 * dot + 6 * gap, gap };
}

// An SVG of the text in dots, at most `dot` big and shrunk to fit `width`.
function dotMatrix(text, dot = 4, width = 0) {
  while (width && dot > 2 && dmSize(text, dot).width > width) dot -= 0.5;
  const ns = "http://www.w3.org/2000/svg";
  const svg = document.createElementNS(ns, "svg");
  svg.classList.add("dm");
  svg.setAttribute("role", "img");
  drawDots(svg, text, dot);
  return svg;
}

function drawDots(svg, text, dot) {
  const { width, height, gap } = dmSize(text, dot);
  svg.setAttribute("width", width);
  svg.setAttribute("height", height);
  svg.setAttribute("viewBox", `0 0 ${width} ${height}`);
  svg.setAttribute("aria-label", text);
  svg.dataset.dot = dot;
  let x = 0;
  let out = "";
  for (const c of text) {
    const rows = glyph(c);
    rows.forEach((row, r) => {
      [...row].forEach((on, col) => {
        if (on === "1") out += `<circle cx="${x + col * (dot + gap) + dot / 2}" cy="${r * (dot + gap) + dot / 2}" r="${dot / 2}"/>`;
      });
    });
    x += rows[0].length * dot + (rows[0].length - 1) * gap + Math.round(dot * 1.2);
  }
  svg.innerHTML = out;
}

// The cost counts up to its new value, as on the Mac.
function countUp(svg, from, to, format) {
  if (from == null || from === to || reduceMotion.matches) return;
  const dot = Number(svg.dataset.dot);
  const start = performance.now();
  const step = (now) => {
    const k = Math.min(1, (now - start) / 650);
    drawDots(svg, format(from + (to - from) * (1 - (1 - k) ** 3)), dot);
    if (k < 1 && svg.isConnected) requestAnimationFrame(step);
  };
  requestAnimationFrame(step);
}

// --- Periods and bars -----------------------------------------------------------------------

function periodIDs() {
  const ids = ["today", "week", "month", "year", "all"];
  if (S.prefs.show_last30) ids.splice(3, 0, "last30");
  return ids;
}

const iso = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, "0")}-${String(d.getDate()).padStart(2, "0")}`;

// Daily bars for today (last 14 days), week (from Monday), month and 30 days; monthly for year and all.
function bars(pid, daily, today = new Date()) {
  today = new Date(today.getFullYear(), today.getMonth(), today.getDate());
  const sum = (entries) => {
    const costs = {}, toks = {};
    for (const e of entries) for (const [p, x] of Object.entries(e.providers)) {
      costs[p] = (costs[p] || 0) + x.cost;
      toks[p] = (toks[p] || 0) + x.tokens;
    }
    return { costs, tokens: toks };
  };
  if (pid === "year" || pid === "all") {
    const months = {};
    for (const d of daily) {
      if (pid === "year" && Number(d.date.slice(0, 4)) !== today.getFullYear()) continue;
      (months[d.date.slice(0, 7)] ||= []).push(d);
    }
    const keys = Object.keys(months).sort();
    let m = pid === "year" ? new Date(today.getFullYear(), 0, 1) : keys.length ? day(`${keys[0]}-01`) : today;
    m = new Date(m.getFullYear(), m.getMonth(), 1);
    const out = [];
    while (m <= today) {
      const key = iso(m).slice(0, 7);
      out.push({ key, day: new Date(m), monthly: true, ...sum(months[key] || []) });
      m = new Date(m.getFullYear(), m.getMonth() + 1, 1);
    }
    return out;
  }
  const byDate = Object.fromEntries(daily.map((d) => [d.date, d]));
  let start;
  if (pid === "month") start = new Date(today.getFullYear(), today.getMonth(), 1);
  else if (pid === "last30") start = new Date(today.getFullYear(), today.getMonth(), today.getDate() - 29);
  else if (pid === "week") start = new Date(today.getFullYear(), today.getMonth(), today.getDate() - ((today.getDay() + 6) % 7));
  else start = new Date(today.getFullYear(), today.getMonth(), today.getDate() - 13);
  const out = [];
  for (let d = start; d <= today; d = new Date(d.getFullYear(), d.getMonth(), d.getDate() + 1)) {
    const key = iso(d);
    out.push({ key, day: new Date(d), ...sum(byDate[key] ? [byDate[key]] : []) });
  }
  return out;
}

// The monthly fee scaled to the days elapsed in the period (30.44 days per month).
function subscriptionFee(monthly, start, fallbackStart) {
  if (monthly <= 0) return 0;
  const today = new Date(new Date().toDateString());
  const first = start || fallbackStart ? day(start || fallbackStart) : today;
  return monthly * (Math.round((today - new Date(first.toDateString())) / 864e5) + 1) / 30.44;
}

// --- Limits: one card per tool and window ----------------------------------------------------
// A reading measured here beats the live quota, which beats a plan estimate; a stale reading
// shows only when nothing newer exists.

const RANK = { measured: 4, live: 3, derived: 2, stale: 1 };

function windowRank(id) {
  if (id === "session" || id.endsWith("-5h")) return 0;
  if (id === "weekly" || id.endsWith("-weekly")) return 1;
  if (id.startsWith("weekly_")) return 2;
  if (id === "monthly") return 3;
  return 4;
}

function limitBoard() {
  const by = {};
  const put = (pid, w) => {
    const b = (by[pid] ||= { id: pid, plan: null, windows: {} });
    const cur = b.windows[w.id];
    if (!cur || RANK[w.kind] > RANK[cur.kind]) b.windows[w.id] = w;
  };
  for (const l of S.snapshot?.limits || []) {
    for (const w of l.windows || []) {
      const kind = l.source === "plan" ? "derived" : w.confidence === "stale" ? "stale" : "measured";
      put(l.id, { id: w.id, label: w.label, used: w.used_percent, resets: w.resets_at, minutes: w.minutes, kind, pace: w.pace, spend: w.spend });
    }
    if (l.plan && by[l.id]) by[l.id].plan ||= l.plan;
  }
  if (S.prefs.show_quotas) {
    const spends = S.snapshot?.quota_spend || [];
    for (const p of S.quota?.providers || []) {
      for (const w of p.windows || []) {
        if (!(w.used_percent > 0 || w.resets_at)) continue;
        const spend = spends.find((x) => x.provider === p.id && x.window === w.id)?.spend;
        put(p.id, { id: w.id, label: w.label, used: w.used_percent, resets: w.resets_at, kind: "live", spend });
      }
      if (p.plan && by[p.id]) by[p.id].plan ||= p.plan;
    }
  }
  return ORDER.filter((id) => by[id]).map((id) => ({
    ...by[id],
    windows: Object.values(by[id].windows).sort((a, b) => windowRank(a.id) - windowRank(b.id) || a.id.localeCompare(b.id)),
  }));
}

function windowShort(w) {
  if (SHORT_WINDOWS[w.id]) return t(SHORT_WINDOWS[w.id]);
  if (w.id.startsWith("model:")) return w.id.slice(6).replace(/^(gemini|claude|gpt)-/, "");
  return w.label || w.id;
}

function windowTitle(w) {
  if (WINDOW_NAMES[w.id]) return t(WINDOW_NAMES[w.id]);
  if (w.id.startsWith("model:")) return w.id.slice(6);
  return w.label || w.id;
}

const KIND_BADGE = { live: "live", derived: "estimate", stale: "old" };

// The one sentence a tool page opens with.
function toolSentence(cards) {
  const real = cards.filter((w) => w.kind === "measured" || w.kind === "live");
  const full = real.find((w) => w.used >= 100);
  if (full) return { text: full.resets ? t("Limit reached · back {t}", { t: when(full.resets) }) : t("Limit reached"), tone: "over" };
  const heading = real.find((w) => w.pace?.exhausts_at && w.pace.risk !== "healthy");
  if (heading) return { text: t("{w} runs out ~{t}", { w: windowTitle(heading), t: when(heading.pace.exhausts_at) }), tone: "warn" };
  if (real.length) {
    const tight = real.reduce((a, b) => (b.used > a.used ? b : a));
    const left = Math.max(0, 100 - tight.used);
    return { text: left >= 50 ? t("{p} left · plenty of room", { p: percent(left) }) : t("{p} left · lasts to the reset", { p: percent(left) }), tone: "" };
  }
  return { text: cards.length ? t("Estimates only") : t("No limit reading yet"), tone: "" };
}

// How far use runs ahead of time in a window with a known length: +12 means 12 points ahead.
function tempo(w) {
  if (!w.minutes || !w.resets) return null;
  const elapsed = 1 - (new Date(w.resets) - Date.now()) / (w.minutes * 60000);
  if (elapsed <= 0.05 || elapsed > 1) return null;
  return Math.round(w.used - elapsed * 100);
}

// --- Panel ----------------------------------------------------------------------------------

function toolTabs() {
  const seen = new Set();
  for (const x of S.snapshot?.periods?.all?.by_provider || []) seen.add(x.id);
  for (const l of S.snapshot?.limits || []) seen.add(l.id);
  for (const [id, state] of Object.entries(S.snapshot?.coverage?.sources || {})) if (state === "ok" || state === "partial") seen.add(id);
  return TOOL_TABS.filter((id) => seen.has(id) && !S.prefs.disabled.includes(id));
}

function workingSession() {
  return (S.sessions || []).filter((x) => x.state === "working")
    .sort((a, b) => new Date(b.last_event_at || 0) - new Date(a.last_event_at || 0))[0];
}

function renderPanel() {
  const root = $("panel");
  const animate = animateNext && !reduceMotion.matches;
  const tools = toolTabs();
  if (tab !== "overview" && !tools.includes(tab)) tab = "overview";
  const sections = [header(), tabsBar(tools)];
  if (!S.snapshot?.periods) sections.push(placeholder());
  else if (tab === "overview") sections.push(...overview());
  else sections.push(...toolPage(tab));
  sections.push(footer());
  sections.forEach((el, i) => el.style.setProperty("--i", i));

  const stack = h("div", { class: `stack${animate ? "" : " shown"}` }, sections);
  const scroll = root.scrollTop;
  root.replaceChildren(stack);
  root.scrollTop = animate ? 0 : scroll;
  for (const seg of stack.querySelectorAll(".seg")) placeThumb(seg, !animate);
  startTerminal();
  const grow = () => {
    for (const i of stack.querySelectorAll(".bar i")) i.style.width = i.dataset.w;
    for (const c of stack.querySelectorAll(".chart.grow")) c.classList.remove("grow");
  };
  if (animate) {
    stack.getBoundingClientRect();
    requestAnimationFrame(() => {
      stack.classList.add("shown");
      requestAnimationFrame(grow);
    });
  } else {
    for (const i of stack.querySelectorAll(".bar i, .chart .col i")) i.style.transition = "none";
    grow();
  }
  animateNext = false;
}

// The top line: the name, what is working, a tiny terminal typing the panel's own numbers, a status pill.
function header() {
  const w = workingSession();
  const sub = w ? `${projectName(w.project)} · ${NAMES[w.provider] || w.provider}` : fmtDate(new Date(), { weekday: "short", day: "numeric", month: "short" });
  return h("div", { class: "head" },
    h("div", { class: "brand" }, h("b", null, "Burnrate"), h("small", null, sub)),
    h("div", { class: "term", id: "term", "aria-hidden": "true" }),
    h("div", { class: `status${w ? " live" : ""}` }, h("i"), w ? t("Working") : t("Idle")));
}

function terminalLines() {
  const lines = ["$ burnrate"];
  const today = S.snapshot?.periods?.today;
  if (today) lines.push(`${t("today")} ~${money(today.cost)}`, `${tokens(today.tokens.total)} ${t("tokens")}`);
  for (const b of limitBoard().slice(0, 3)) {
    const top = b.windows.filter((w) => w.kind !== "stale").sort((a, c) => c.used - a.used)[0];
    if (top) lines.push(`${NAMES[b.id]} ${percent(top.used)}`);
  }
  const w = workingSession();
  if (w) lines.push(`${NAMES[w.provider] || w.provider} ${t("working")}`);
  return lines;
}

// The terminal keeps typing where it was when the panel redraws; only its lines are refreshed.
const term = { timer: 0, lines: [], line: 0, ch: 0, pause: 0 };
function startTerminal() {
  term.lines = terminalLines();
  if (term.line >= term.lines.length) { term.line = 0; term.ch = 0; }
  const show = () => {
    const el = $("term");
    if (!el) return;
    const prev = term.line > 0 ? term.lines[term.line - 1] : term.lines.at(-1);
    el.replaceChildren(h("div", { class: "ln" }, prev), h("div", { class: "ln" }, term.lines[term.line].slice(0, term.ch), h("span", { class: "cur" })));
  };
  if (reduceMotion.matches) { term.line = term.lines.length - 1; term.ch = term.lines[term.line].length; show(); return; }
  show();
  if (term.timer) return;
  term.timer = setInterval(() => {
    if (!$("term")) { clearInterval(term.timer); term.timer = 0; return; }
    if (term.pause > 0) { term.pause--; return; }
    term.ch++;
    show();
    if (term.ch >= term.lines[term.line].length) {
      term.line = (term.line + 1) % term.lines.length;
      term.ch = 0;
      term.pause = term.line === 0 ? 40 : 14;
    }
  }, 50);
}

function tabsBar(tools) {
  const bar = h("div", { class: "tabs", role: "tablist" });
  const add = (id, content, name) => bar.append(h("button", {
    class: `tab${tab === id ? " on" : ""}`, role: "tab", "aria-selected": String(tab === id), title: name,
    onclick: () => openTab(id),
  }, content, h("span", null, name)));
  add("overview", icon("grid", 16), t("Overview"));
  for (const id of tools) add(id, h("img", { src: `logos/${id}.png`, alt: "" }), NAMES[id]);
  return bar;
}

function openTab(id) {
  if (id === tab) return;
  tab = id;
  animateNext = true;
  renderPanel();
}

function seg(options, value, onPick) {
  const box = h("div", { class: "seg" }, h("i", { class: "thumb" }));
  for (const [v, text] of options) {
    box.append(h("button", {
      class: v === value ? "on" : "",
      onclick: (e) => {
        for (const b of box.querySelectorAll("button")) b.classList.toggle("on", b === e.currentTarget);
        placeThumb(box);
        onPick(v);
      },
    }, text));
  }
  return box;
}

function placeThumb(box, instant) {
  const on = box.querySelector("button.on");
  const thumb = box.querySelector(".thumb");
  if (!on || !thumb) return;
  if (instant) thumb.style.transition = "none";
  requestAnimationFrame(() => {
    thumb.style.left = `${on.offsetLeft}px`;
    thumb.style.width = `${on.offsetWidth}px`;
    if (instant) requestAnimationFrame(() => { thumb.style.transition = ""; });
  });
}

// Overview: the boxes the user keeps, in their order; two half boxes share a row.
function overview() {
  const ids = periodIDs();
  if (!ids.includes(period)) period = ids.includes(S.prefs.default_period) ? S.prefs.default_period : "today";
  const snap = S.snapshot;
  const p = snap.periods[period];
  const out = [seg(ids.map((id) => [id, t(PERIODS[id])]), period, (v) => { period = v; animateNext = true; setTimeout(renderPanel, 180); })];
  const order = (S.prefs.panel_order?.length ? S.prefs.panel_order : DEFAULT_ORDER).filter((id) => !(S.prefs.hidden_tiles || []).includes(id));
  const build = {
    cost: () => costTile(p, snap), limits: limitsTile, tokens: () => tokensTile(p), active: () => activeTile(p),
    spend: () => spendTile(p, snap), tools: () => toolsTile(p, snap), projects: () => projectsTile(p),
    sessions: sessionsTile, docker: dockerTile, coverage: () => coverageTile(snap.coverage),
  };
  let half = null;
  for (const id of order) {
    const el = build[id]?.();
    if (!el) continue;
    if (id === "tokens" || id === "active") {
      if (half) { out.push(h("div", { class: "row2" }, half, el)); half = null; } else half = el;
      continue;
    }
    if (half) { out.push(half); half = null; }
    out.push(el);
  }
  if (half) out.push(half);
  return out;
}

function costTile(p, snap) {
  const text = `~${money(p.cost)}${p.unpriced_tokens > 0 ? "+" : ""}`;
  const dm = dotMatrix(text, 6, 300);
  countUp(dm, shownCost, p.cost, (v) => `~${money(v)}${p.unpriced_tokens > 0 ? "+" : ""}`);
  shownCost = p.cost;
  const notes = [];
  if (period === "month" && p.forecast) notes.push(t("On pace for ~{c} this month", { c: money(p.forecast) }));
  const budget = period === "today" ? S.prefs.daily_budget : period === "month" ? S.prefs.monthly_budget : 0;
  let over = false;
  if (budget > 0) {
    over = p.cost >= budget;
    notes.push(t("{p} of the budget", { p: percent((p.cost / budget) * 100) }));
  }
  const monthly = Object.values(S.prefs.subscriptions || {}).reduce((a, b) => a + (b > 0 ? b : 0), 0);
  const fee = subscriptionFee(monthly, p.start, snap.daily?.[0]?.date);
  if (fee > 0) {
    const m = p.cost / fee;
    let mult = m >= 10 ? m.toFixed(0) : m.toFixed(1);
    if (lang === "tr") mult = mult.replace(".", ",");
    notes.push(t("plans paid back {m}×", { m: mult }));
  }
  const el = tile("",
    label(t("API list price"), t(PERIODS[period])),
    h("div", { class: over ? "over" : "" }, dm),
    notes.length ? h("div", { class: "foot" }, notes.join(" · ")) : null);
  el.id = "cost";
  return el;
}

function limitsTile() {
  const board = limitBoard().filter((b) => TOOL_TABS.includes(b.id) || b.windows.some((w) => w.kind !== "derived"));
  const tools = toolTabs();
  const cards = tools.map((id) => board.find((b) => b.id === id) || { id, windows: [] });
  for (const b of board) if (!cards.some((c) => c.id === b.id)) cards.push(b);
  if (!cards.length) return null;
  const grid = h("div", { class: "row3" });
  for (const b of cards.slice(0, 3)) {
    const windows = b.windows.slice(0, 3);
    const el = tile(`lim${tools.includes(b.id) ? " click" : ""}`, label(NAMES[b.id], null, mark(b.id, 13)),
      windows.length ? windows.map((w) => {
        const used = Math.min(100, w.used);
        const tight = w.used >= 90;
        return h("div", { class: "w", title: `${windowTitle(w)} · ${t("{u} used, {l} left", { u: percent(used), l: percent(100 - used) })}${w.resets ? ` · ${resetText(w.resets)}` : ""}${KIND_BADGE[w.kind] ? ` · ${t(KIND_BADGE[w.kind])}` : ""}` },
          h("span", null, windowShort(w)), bar(used / 100, tight ? "var(--over)" : COLORS[b.id]),
          h("b", { class: tight ? "over" : "", style: w.kind === "stale" ? "opacity:.5" : "" }, percent(w.used)));
      }) : h("div", { class: "none" }, b.id === "claude" && !S.statusline?.installed ? t("Allow the status line in Settings") : t("No reading yet")));
    if (tools.includes(b.id)) el.addEventListener("click", () => openTab(b.id));
    else if (b.id === "claude") el.addEventListener("click", () => go("settings", "limits"));
    grid.append(el);
  }
  return h("div", { class: "limits" }, h("div", { class: "sect" }, h("span", null, t("Limits")), h("span", { class: "spacer" }), h("span", null, t("used"))), grid);
}

function tokensTile(p) {
  return tile("", label(t("Tokens")), dotMatrix(tokens(p.tokens.total), 4, 130),
    h("div", { class: "foot" }, `${t("out")} ${tokens(p.tokens.output)} · ${t("cache")} ${tokens(p.tokens.cache_read + p.tokens.cache_write)}`));
}

function activeTile(p) {
  const hrs = Math.floor(p.active_s / 3600), mins = Math.floor((p.active_s % 3600) / 60);
  return tile("", label(t("Active time")), dotMatrix(hrs ? `${hrs}h ${mins}m` : `${mins}m`, 4, 130),
    h("div", { class: "foot" }, t("{n} sessions", { n: p.sessions })));
}

function chart(list, ids, opts = {}) {
  const totals = list.map((b) => ids.reduce((a, id) => a + (b.costs[id] || 0), 0));
  const peak = Math.max(...totals, 0);
  const box = h("div", { class: "chart grow", style: opts.height ? `height:${opts.height}px` : "" });
  let tip = null;
  list.forEach((b, i) => {
    const total = totals[i];
    const col = h("div", { class: `col${total > 0 ? "" : " empty"}` });
    for (const id of ids) {
      const c = b.costs[id] || 0;
      if (c > 0 && peak > 0) col.append(h("i", { style: `height:${(c / peak) * 100}%;background:${COLORS[id] || "#999"}` }));
    }
    col.addEventListener("pointerenter", () => {
      tip?.remove();
      const name = b.monthly ? fmtDate(b.day, { month: "long", year: "numeric" }) : fmtDate(b.day, { weekday: "short", day: "numeric", month: "short" });
      const tok = ids.reduce((a, id) => a + (b.tokens[id] || 0), 0);
      tip = h("div", { class: "tip num", style: `left:${((i + 0.5) / list.length) * 100}%` }, h("b", null, name), h("br"), `~${money(total)} · ${tokens(tok)}`);
      box.append(tip);
    });
    box.append(col);
  });
  box.addEventListener("pointerleave", () => { tip?.remove(); tip = null; });
  const first = list[0], last = list.at(-1);
  const fmt = (b) => b.monthly ? fmtDate(b.day, { month: "short" }) : fmtDate(b.day, { day: "numeric", month: "short" });
  return [box, list.length > 1 ? h("div", { class: "axis" }, h("span", null, fmt(first)), h("span", null, fmt(last))) : null];
}

function spendTile(p, snap) {
  const list = bars(period, snap.daily || []);
  const ids = ORDER.filter((id) => list.some((b) => b.costs[id] > 0));
  return tile("", label(t("Spend"), period === "today" ? t("14 days") : t(PERIODS[period])), chart(list, ids));
}

function toolsTile(p) {
  const tools = toolTabs();
  const rows = h("div", { class: "rows" });
  for (const x of p.by_provider) {
    const open = tools.includes(x.id);
    rows.append(h("div", null,
      h("div", { class: `line${open ? " click" : ""}`, title: x.top_model ? t("Top model: {m}", { m: x.top_model }) : null, onclick: open ? () => openTab(x.id) : null },
        mark(x.id), h("span", { class: "name" }, NAMES[x.id] || x.id),
        h("span", { class: "val" }, cost(x.cost, x.unpriced_tokens)), h("span", { class: "sub", style: "width:44px;text-align:right" }, tokens(x.tokens.total))),
      h("div", { style: "margin-top:5px" }, bar(x.share, COLORS[x.id]))));
  }
  if (!p.by_provider.length) rows.append(h("div", { class: "note" }, t("No usage in this period.")));
  const unpriced = S.snapshot.coverage?.unpriced_models || [];
  if (unpriced.length) rows.append(h("div", { class: "note" }, t("No price yet for {models}; counted as tokens only.", { models: unpriced.join(", ") })));
  return tile("", label(t("Tools")), rows);
}

function projectsTile(p) {
  if (!p.by_project?.length) return null;
  const rows = h("div", { class: "rows" });
  for (const x of p.by_project.slice(0, 5)) {
    rows.append(h("div", { class: "line" },
      h("span", { style: "display:flex;gap:3px" }, x.providers.map((id) => h("i", { class: "dot", style: `--c:${COLORS[id] || "#999"}` }))),
      h("span", { class: "name" }, projectName(x.name)),
      h("span", { class: "val" }, cost(x.cost, x.unpriced_tokens)), h("span", { class: "sub", style: "width:44px;text-align:right" }, tokens(x.tokens))));
  }
  return tile("", label(t("Projects"), t(PERIODS[period])), rows);
}

function clientLabel(x) {
  const c = (x.client || "").toLowerCase();
  if (!c) return "";
  if (c === "cli") return "CLI";
  for (const [k, v] of [["vscode", "VS Code"], ["jetbrains", "JetBrains"], ["desktop", "Desktop"], ["sdk", "SDK"], ["web", "Web"]]) if (c.includes(k)) return v;
  const rest = c.replace("claude-", "");
  return rest[0].toUpperCase() + rest.slice(1);
}

// Live sessions first (working, then the ones waiting for you), then the recent ones: 3, or 10 opened.
function sessionsTile() {
  const working = (x) => x.state === "working";
  const live = [...(S.sessions || [])].sort((a, b) => working(a) !== working(b) ? (working(a) ? -1 : 1)
    : new Date(b.last_event_at || 0) - new Date(a.last_event_at || 0));
  const rows = live.map((x) => {
    const on = working(x);
    const since = on ? x.started_at : x.last_event_at || x.started_at;
    return h("div", { class: "line", title: [NAMES[x.provider], x.branch, clientLabel(x)].filter(Boolean).join(" · ") },
      h("i", { class: `sdot${on ? " on" : ""}`, style: `--c:${COLORS[x.provider] || "#999"}` }),
      h("span", { class: "name" }, projectName(x.project)),
      x.branch ? h("span", { class: "sub" }, x.branch) : null,
      h("span", { class: "val", style: on ? "" : "color:var(--ink2)" }, on ? duration(Math.max(0, (Date.now() - new Date(since)) / 1000)) : t("idle {t}", { t: duration(Math.max(0, (Date.now() - new Date(since)) / 1000)) })));
  });
  for (const x of S.snapshot.recent_sessions || []) {
    if (live.some((s) => s.provider === x.provider && s.project === x.project)) continue;
    rows.push(h("div", { class: "line", title: x.model || "" },
      h("i", { class: "sdot", style: `--c:${COLORS[x.provider] || "#999"}` }),
      h("span", { class: "name" }, projectName(x.project)),
      h("span", { class: "val" }, cost(x.cost, x.unpriced_tokens)),
      h("span", { class: "sub", style: "width:62px;text-align:right" }, ago(x.last_at))));
  }
  if (!rows.length) return null;
  const shown = rows.slice(0, moreSessions ? 10 : 3);
  const toggle = rows.length > 3 ? h("button", { class: "more", onclick: () => { moreSessions = !moreSessions; renderPanel(); } },
    moreSessions ? t("Show less") : t("{n} more", { n: Math.min(10, rows.length) - 3 })) : null;
  return tile("", label(t("Sessions"), live.filter(working).length ? t("{n} working", { n: live.filter(working).length }) : null), h("div", { class: "rows" }, shown, toggle));
}

function dockerTile() {
  const d = S.docker;
  if (!d || d.state === "not_installed") return null;
  if (d.state !== "running") return tile("", label(t("Docker"), null, icon("box", 13)), h("div", { class: "foot" }, t("Docker is not running.")));
  const running = d.containers.filter((c) => c.state === "running").length;
  const projects = [...d.projects].sort((a, b) => (b.unhealthy > 0) - (a.unhealthy > 0) || (b.running < b.containers) - (a.running < a.containers));
  const rows = projects.slice(0, 5).map((x) => h("div", { class: "line" },
    h("i", { class: "dot", style: `--c:${x.unhealthy ? "var(--over)" : x.running === x.containers ? "#6fe0a8" : x.running ? "#ffc069" : "rgba(255,255,255,.3)"}` }),
    h("span", { class: "name" }, x.name || t("Other containers")),
    x.unhealthy ? h("span", { class: "badge", style: "color:var(--over)" }, t("{n} unhealthy", { n: x.unhealthy })) : null,
    h("span", { class: "val" }, `${x.running}/${x.containers}`)));
  if (projects.length > 5) rows.push(h("div", { class: "note" }, t("{n} more projects", { n: projects.length - 5 })));
  return tile("", label(t("Docker"), t("{n} running", { n: running }), icon("box", 13)), h("div", { class: "rows" }, rows.length ? rows : h("div", { class: "note" }, t("No containers."))));
}

function coverageTile(c) {
  if (!c) return null;
  const parts = ORDER.flatMap((id) => {
    const n = c.files?.[id] || 0;
    if (!n) return [];
    const skipped = c.skipped?.[id] || 0;
    return [`${NAMES[id]} ${n}${skipped ? ` (−${skipped})` : ""}`];
  });
  return parts.length ? tile("", label(t("Log coverage"), null, icon("doc", 13)), h("div", { class: "foot" }, t("Log files: {list}", { list: parts.join(" · ") }))) : null;
}

// A tool's page: its limits against the clock, what it cost, the last windows and its sessions.
function toolPage(id) {
  const snap = S.snapshot;
  const cards = limitBoard().find((b) => b.id === id)?.windows || [];
  const board = limitBoard().find((b) => b.id === id);
  const out = [];
  const s = toolSentence(cards);
  const top = tile("", label(NAMES[id], board?.plan ? h("span", { class: "badge" }, board.plan[0].toUpperCase() + board.plan.slice(1)) : null, mark(id)),
    h("div", { class: `say ${s.tone === "over" ? "over" : ""}`, style: "margin-top:8px" }, s.text));
  for (const w of cards) {
    const left = Math.max(0, 100 - w.used);
    const pace = tempo(w);
    const lines = [];
    if (w.pace && w.kind !== "stale") {
      lines.push(w.pace.exhausts_at && w.pace.risk !== "healthy"
        ? h("div", { class: "pace warn" }, t("at this pace full {t}", { t: when(w.pace.exhausts_at) }))
        : h("div", { class: "pace" }, t("→ {p} at the reset", { p: percent(Math.min(999, w.pace.projected_percent)) })));
    } else if (pace != null && Math.abs(pace) >= 5) {
      lines.push(h("div", { class: `pace${pace > 0 ? " warn" : ""}` }, pace > 0 ? t("{p} ahead of the clock", { p: percent(pace) }) : t("{p} behind the clock", { p: percent(-pace) })));
    }
    top.append(h("div", { class: "win", style: "margin-top:12px" },
      h("div", { class: "line" }, h("span", { class: "name" }, windowTitle(w)),
        KIND_BADGE[w.kind] ? h("span", { class: `badge${w.kind === "live" ? " live" : ""}` }, t(KIND_BADGE[w.kind])) : null,
        h("span", { class: "val" }, t("{p} left", { p: percent(left) }))),
      bar(Math.min(100, w.used) / 100, w.used >= 90 ? "var(--over)" : COLORS[id], true),
      h("div", { class: "pace" }, w.resets ? resetText(w.resets) : t("rolling window")), lines));
  }
  if (id === "claude" && !cards.some((w) => w.kind === "measured") && !S.statusline?.installed) {
    top.append(h("div", { class: "line", style: "margin-top:12px" },
      h("span", { class: "note", style: "flex:1;white-space:normal" }, t("Claude's limits are read from its status line once you allow it.")),
      h("button", { class: "btn accent", onclick: () => go("settings", "limits") }, t("Allow…"))));
  }
  out.push(top);

  const today = snap.periods.today.by_provider.find((x) => x.id === id);
  const last30 = snap.periods.last30?.by_provider?.find((x) => x.id === id);
  const main = cards.find((w) => w.spend?.length);
  out.push(tile("", h("div", { class: "stat3" },
    h("div", null, t("Today"), h("b", null, today ? cost(today.cost, today.unpriced_tokens) : "—")),
    h("div", null, t("This window"), h("b", null, main ? cost(main.spend[0].cost, main.spend[0].unpriced_tokens) : "—")),
    h("div", null, t("30 days"), h("b", null, last30 ? cost(last30.cost, last30.unpriced_tokens) : "—")))));

  const list = bars("last30", snap.daily || []);
  if (list.some((b) => b.costs[id] > 0)) out.push(tile("", label(t("Last 30 days")), chart(list, [id], { height: 54 })));

  if (main && main.spend.length > 1) {
    out.push(tile("", label(t("Last windows"), windowTitle(main)), h("div", { class: "rows" }, main.spend.map((x, i) => h("div", { class: "line" },
      h("span", { class: "name" }, i === 0 ? t("Now") : `${fmtDate(new Date(x.start), { weekday: "short" })} ${clock(new Date(x.start))}`),
      h("span", { class: "val" }, cost(x.cost, x.unpriced_tokens)), h("span", { class: "sub", style: "width:44px;text-align:right" }, tokens(x.tokens)))))));
  }

  const burst = snap.burst?.provider === id ? snap.burst : null;
  if (burst) {
    let f = burst.factor.toFixed(1);
    if (lang === "tr") f = f.replace(".", ",");
    out.push(tile("", label(t("Sub-agents"), null, icon("flame", 13)),
      h("div", { class: "say", style: "margin-top:6px" }, t("{n} tokens in the last hour, {f}× your usual agent hour", { n: tokens(burst.tokens), f }))));
  }

  const recent = (snap.recent_sessions || []).filter((x) => x.provider === id).slice(0, 5);
  if (recent.length) {
    out.push(tile("", label(t("Recent sessions")), h("div", { class: "rows" }, recent.map((x) => h("div", { class: "line", title: x.model || "" },
      h("span", { class: "name" }, projectName(x.project)),
      x.model ? h("span", { class: "sub", style: "overflow:hidden;text-overflow:ellipsis" }, x.model.replace(/^(claude|gemini)-/, "")) : null,
      h("span", { class: "val" }, cost(x.cost, x.unpriced_tokens)),
      h("span", { class: "sub", style: "width:62px;text-align:right" }, ago(x.last_at)))))));
  }
  return out;
}

function placeholder() {
  const problem = S.problems?.core;
  return h("div", { class: "placeholder" },
    h("div", { class: problem ? "" : "pulse" }, icon(problem ? "lock" : "doc", 28)),
    h("div", { style: "margin-top:10px" }, problem || t("Reading your logs…")));
}

function footer() {
  const updated = S.updated ? t("Updated {t}", { t: clock(new Date(S.updated)) }) : "";
  const refresh = h("button", {
    class: "ibtn", title: `${t("Refresh")} (Ctrl+R)`,
    onclick: (e) => {
      const b = e.currentTarget;
      b.classList.remove("spin");
      b.getBoundingClientRect();
      b.classList.add("spin");
      call("Refresh");
    },
  }, icon("refresh", 15));
  return h("div", { class: "footer" },
    h("span", { class: "num" }, updated), h("span", { class: "spacer" }), refresh,
    h("button", { class: "ibtn", title: `${t("Settings")} (Ctrl+,)`, onclick: () => go("settings", "general") }, icon("gear", 15)),
    h("button", { class: "ibtn", title: t("More"), onclick: toggleMenu }, icon("more", 15)));
}

function toggleMenu(e) {
  e.stopPropagation();
  const menu = $("menu");
  if (!menu.hidden) { menu.hidden = true; return; }
  const item = (iconName, text, fn) => h("button", { role: "menuitem", onclick: () => { menu.hidden = true; fn(); } }, icon(iconName, 14), text);
  menu.replaceChildren(
    item("download", t("Export CSV…"), () => call("Export", "csv")),
    item("download", t("Export JSON…"), () => call("Export", "json")),
    h("hr"),
    item("power", t("Quit Burnrate"), () => call("Quit")));
  menu.hidden = false;
  menu.querySelector("button").focus();
}
document.addEventListener("click", () => { $("menu").hidden = true; });

// --- Settings -------------------------------------------------------------------------------

let saveTimer = 0;
function save(change, later) {
  Object.assign(S.prefs, change);
  clearTimeout(saveTimer);
  const send = () => call("SavePrefs", S.prefs).then((st) => { if (st) apply(st, true); });
  if (later) saveTimer = setTimeout(send, 400); else send();
}

const sw = (on, onChange, name) => h("button", {
  class: `switch${on ? " on" : ""}`, role: "switch", "aria-checked": String(on), "aria-label": name,
  onclick: (e) => { const b = e.currentTarget; const v = !b.classList.contains("on"); b.classList.toggle("on", v); b.setAttribute("aria-checked", String(v)); onChange(v); },
});

function select(value, options, onChange) {
  const el = h("select", { onchange: (e) => onChange(e.target.value) });
  for (const [v, text] of options) el.append(h("option", { value: v, selected: v === value }, text));
  return el;
}

const srow = (iconName, title, detail, control) => h("div", { class: "srow" },
  iconName ? h("span", { class: "ico" }, icon(iconName, 16)) : null,
  h("div", { class: "text" }, h("b", null, title), detail ? h("small", null, detail) : null), control);

const group = (title, rows, foot) => [
  title ? h("div", { class: "group-title" }, title) : null,
  h("div", { class: "group" }, rows),
  foot ? h("div", { class: "gfoot" }, foot) : null,
];

// A field showing a USD amount in the chosen currency.
function amountField(usd, onChange) {
  const cur = currency();
  const shown = usd > 0 ? Math.round(usd * cur.rate * 100) / 100 : "";
  return h("input", {
    class: "field num", type: "number", min: "0", step: "any", value: shown, placeholder: "—", "aria-label": cur.code,
    oninput: (e) => { const v = parseFloat(e.target.value); onChange(v > 0 ? v / cur.rate : 0); },
  });
}

function renderSettings() {
  const el = $("settings");
  el.classList.toggle("wide", settingsWindow || el.clientWidth >= 600);
  if (page === "welcome") { renderWelcome(); return; }
  if (!TABS.some(([id]) => id === page)) page = "general";
  const nav = h("nav", { class: "nav", "aria-label": t("Settings") },
    h("button", { class: "back", title: t("Back"), onclick: () => go("panel") }, icon("back", 15)),
    h("div", { class: "who" }, h("span", { class: "mark" }, icon("flame", 18)),
      h("div", null, h("b", null, "Burnrate"), h("small", null, t("Version {v}", { v: S.version })))));
  for (const [id, name] of TABS) {
    nav.append(h("button", { class: id === page ? "on" : "", "aria-current": id === page ? "page" : null,
      onclick: () => { page = id; renderSettings(); } }, icon(PAGE_ICONS[id], 16), t(name)));
  }
  const body = { general: generalPage, panel: panelPage, layout: layoutPage, limits: limitsPage, money: moneyPage, tools: toolsPage, tray: trayPage }[page]();
  const title = TABS.find(([id]) => id === page)[1];
  const scroll = el.querySelector(".page")?.scrollTop || 0;
  el.replaceChildren(h("div", { class: "shell" }, nav, h("main", { class: "page" }, h("h1", null, t(title)), body)));
  if (el.dataset.page === page) el.querySelector(".page").scrollTop = scroll;
  el.dataset.page = page;
  for (const s of el.querySelectorAll(".seg")) placeThumb(s, true);
}

function checkUpdate() {
  if (updateState.state === "checking") return;
  updateState = { state: "checking" };
  renderSettings();
  Promise.resolve(call("CheckUpdate")).then((res) => {
    updateState = res && res.state ? res : { state: "failed" };
  }).catch(() => { updateState = { state: "failed" }; }).finally(() => { if (view === "settings") renderSettings(); });
}

function updateRow() {
  const u = updateState;
  let detail = t("Checks GitHub Releases only when you click.");
  let control = h("button", { class: "btn", onclick: checkUpdate }, t("Check for updates"));
  if (u.state === "checking") {
    control = h("button", { class: "btn", disabled: true }, t("Checking…"));
  } else if (u.state === "up_to_date") {
    detail = h("span", { class: "ok" }, t("You have the latest version."));
    control = h("button", { class: "btn", onclick: checkUpdate }, t("Check again"));
  } else if (u.state === "available") {
    detail = t("Version {v} is available", { v: u.version });
    control = h("div", { class: "btns" },
      h("button", { class: "btn accent", onclick: () => call("OpenURL", u.download_url || u.page_url) }, t("Download")),
      h("button", { class: "btn", onclick: checkUpdate }, t("Check again")));
  } else if (u.state === "failed") {
    detail = h("span", { class: "bad" }, t("Could not check for updates."));
    control = h("button", { class: "btn", onclick: checkUpdate }, t("Try again"));
  }
  return srow("download", t("Version {v}", { v: S.version }), detail, control);
}

function generalPage() {
  const p = S.prefs;
  return [
    group(null, [
      srow("globe", t("Language"), null, seg([["system", t("System")], ["en", "English"], ["tr", "Türkçe"]], p.language, (v) => save({ language: v }))),
      srow("panel", t("Opens on"), t("The period Overview shows first"), select(p.default_period, periodIDs().map((id) => [id, t(PERIODS[id])]), (v) => { period = v; save({ default_period: v }); })),
      srow("power", t("Launch at login"), null, sw(p.launch_at_login, (v) => save({ launch_at_login: v }), t("Launch at login"))),
      srow("speaker", t("Sound"), t("When a tool finishes its turn"), select(p.sound, [["off", t("Off")], ["every_turn", t("Every finished turn")], ["long_turns", t("Turns over 2 minutes")]], (v) => save({ sound: v }))),
    ]),
    group(t("Prices"), [
      srow("refresh", t("Refresh prices online"), t("models.dev, once a day"), sw(p.refresh_prices, (v) => save({ refresh_prices: v }), t("Refresh prices online"))),
    ], t("Costs are worked out from list prices for API use. With this off, the copy shipped with the app is used.")),
    group(t("Updates"), [updateRow()]),
    h("div", { class: "gfoot", style: "margin-top:18px" }, `Burnrate ${S.version} · ${t("Logs are only read, never changed.")}`),
  ];
}

function panelPage() {
  const p = S.prefs;
  return [
    group(null, [
      srow("eye", t("Open with the working tool"), t("The panel opens on the tab of the tool that is working"), sw(p.open_on_tool, (v) => save({ open_on_tool: v }), t("Open with the working tool"))),
      srow("chart", t("30-day period"), t("Adds 30d to the period picker"), sw(p.show_last30, (v) => { if (!v && period === "last30") period = "today"; save({ show_last30: v }); }, t("30-day period"))),
    ]),
    group(t("Tray"), [
      srow("tray", t("Tooltip shows"), null, select(p.tray_text, [["today_cost", t("Today's cost")], ["week_cost", t("This week's cost")], ["today_tokens", t("Today's tokens")], ["none", t("Nothing")]], (v) => save({ tray_text: v }))),
    ]),
  ];
}

// Overview's boxes, dragged into order like a home screen; − hides one, + brings it back.
let dragging = null;
function layoutPage() {
  const p = S.prefs;
  const order = p.panel_order?.length ? [...p.panel_order] : [...DEFAULT_ORDER];
  const hidden = new Set(p.hidden_tiles || []);
  const shown = order.filter((id) => !hidden.has(id));
  const store = (nextOrder, nextHidden) => { save({ panel_order: nextOrder, hidden_tiles: [...nextHidden] }); renderSettings(); };
  const list = h("div", { class: "lay" }, shown.map((id) => {
    const row = srow(null, t(TILE_NAMES[id]), id === "tokens" || id === "active" ? t("Half width: two share a row") : null,
      h("button", { class: "round rm", title: t("Hide {name}", { name: t(TILE_NAMES[id]) }), onclick: () => store(order, new Set([...hidden, id])) }, "−"));
    row.prepend(h("span", { class: "grip", "aria-hidden": "true" }, "⋮⋮"), h("span", { class: "ico" }, icon(TILE_ICONS[id], 16)));
    row.draggable = true;
    row.addEventListener("dragstart", (e) => { dragging = id; row.classList.add("drag"); e.dataTransfer.effectAllowed = "move"; });
    row.addEventListener("dragend", () => { dragging = null; row.classList.remove("drag"); });
    row.addEventListener("dragover", (e) => { e.preventDefault(); row.classList.add("target"); });
    row.addEventListener("dragleave", () => row.classList.remove("target"));
    row.addEventListener("drop", (e) => {
      e.preventDefault();
      if (!dragging || dragging === id) return;
      const next = order.filter((x) => x !== dragging);
      next.splice(next.indexOf(id), 0, dragging);
      store(next, hidden);
    });
    row.tabIndex = 0;
    row.addEventListener("keydown", (e) => {
      if (!e.altKey || (e.key !== "ArrowUp" && e.key !== "ArrowDown")) return;
      e.preventDefault();
      const i = shown.indexOf(id), j = i + (e.key === "ArrowUp" ? -1 : 1);
      if (j < 0 || j >= shown.length) return;
      const next = order.filter((x) => x !== id);
      next.splice(next.indexOf(shown[j]) + (j > i ? 1 : 0), 0, id);
      store(next, hidden);
    });
    return row;
  }));
  const off = order.filter((id) => hidden.has(id)).map((id) => {
    const row = srow(TILE_ICONS[id], t(TILE_NAMES[id]), null,
      h("button", { class: "round add", title: t("Show {name}", { name: t(TILE_NAMES[id]) }), onclick: () => { hidden.delete(id); store(order, hidden); } }, "+"));
    row.classList.add("off");
    return row;
  });
  return [
    h("div", { class: "group-title" }, t("Shown on Overview")),
    list,
    h("div", { class: "gfoot" }, t("Drag a box to move it, or press Alt+↑ and Alt+↓.")),
    off.length ? group(t("Hidden"), off) : null,
    h("div", { style: "margin-top:16px" }, h("button", { class: "btn", style: "background:rgba(255,255,255,.55);color:var(--sand-ink)", onclick: () => store([...DEFAULT_ORDER], new Set(DEFAULT_HIDDEN)) }, t("Default layout"))),
  ];
}

// Claude's status line: allowed only by a click here, undone exactly.
function statusLineRow() {
  const st = S.statusline;
  let detail = t("Claude Code passes its limits to its status line. Burnrate keeps only those numbers and runs your own status line behind it.");
  let control = h("button", { class: "btn accent", onclick: () => call("AllowStatusLine") }, t("Allow"));
  if (S.problems?.statusline) detail = h("span", { class: "bad" }, S.problems.statusline);
  if (st?.installed) {
    detail = st.reading_at ? t("Allowed · last reading {t}", { t: ago(st.reading_at) }) : t("Allowed · the first reading comes with Claude Code's next reply");
    control = h("button", { class: "btn", onclick: () => call("UndoStatusLine") }, t("Undo"));
  } else if (st?.other_command) {
    detail = t("Your status line keeps working: Burnrate runs it behind its own and passes its output through.");
  }
  return srow("terminal", t("Claude: status line"), detail, control);
}

function readingDetail(id) {
  const b = limitBoard().find((x) => x.id === id);
  const w = b?.windows.find((x) => x.kind === "measured");
  if (w) return h("span", { class: w.used >= 90 ? "bad" : "" }, `${windowTitle(w)} · ${t("{u} used, {l} left", { u: percent(Math.min(100, w.used)), l: percent(Math.max(0, 100 - w.used)) })}`);
  return { codex: t("Read from its logs once Codex reports a limit"), antigravity: t("Read from its logs when a model runs out"), copilot: t("Read from its logs when the monthly allowance runs out") }[id];
}

function limitsPage() {
  const p = S.prefs;
  const plan = (id, choices) => select(p.plans?.[id] || "", [["", t("Not set")], ...choices], (v) => {
    const plans = { ...p.plans };
    if (v) plans[id] = v; else delete plans[id];
    save({ plans });
  });
  return [
    group(t("Measured on this computer"), [
      statusLineRow(),
      srow("doc", "Codex", readingDetail("codex"), h("span", { class: "badge" }, t("automatic"))),
      srow("doc", "Antigravity", readingDetail("antigravity"), h("span", { class: "badge" }, t("automatic"))),
      srow("doc", "Copilot", readingDetail("copilot"), h("span", { class: "badge" }, t("automatic"))),
    ], t("Nothing goes over the network for these. ~/.claude/settings.json changes only after you click Allow, with a backup; Undo puts the file back byte for byte.")),
    group(t("Plans"), [
      srow("card", t("Claude plan"), t("Estimates the windows Claude does not report"), plan("claude", [["pro", "Pro"], ["max-5x", "Max 5x"], ["max-20x", "Max 20x"]])),
      srow("card", t("Copilot plan"), t("Estimates the monthly allowance"), plan("copilot", [["pro", "Pro"], ["pro-plus", "Pro+"], ["max", "Max"], ["business", "Business"], ["enterprise", "Enterprise"]])),
    ], t("Estimates are marked as such and never alert.")),
    group(t("Alerts"), [
      srow("bell", t("Limit alerts"), t("A notification at 80% and 100% of a measured window, once per window"), sw(p.limit_alerts, (v) => save({ limit_alerts: v }), t("Limit alerts"))),
    ]),
    group(t("Live quota"), [
      srow("globe", t("Live quota over the network"), t("Off by default"), sw(p.show_quotas, (v) => save({ show_quotas: v }), t("Live quota over the network"))),
    ], t("The one part that goes online. It reads the sign-in Claude Code (.credentials.json) and Codex (auth.json) saved, without changing or keeping it, and sends it only to their own usage endpoints, api.anthropic.com and chatgpt.com. Antigravity is asked through its CLI (agy /usage), only when its Google sign-in is saved.")),
  ];
}

function moneyPage() {
  const p = S.prefs;
  const cur = currency();
  const downloaded = S.snapshot?.fx?.rates?.[p.currency];
  let status = t("No rate yet: costs stay in USD");
  if (p.manual_rates?.[p.currency] > 0) status = t("Typed in by hand");
  else if (downloaded) status = t("1 USD = {rate} {code} · {date}", { rate: downloaded.toFixed(2), code: p.currency, date: S.snapshot.fx.date });
  const rows = [srow("coin", t("Show costs in"), null, seg([["USD", "USD"], ["EUR", "EUR"], ["TRY", "TRY"]], p.currency, (v) => save({ currency: v })))];
  if (p.currency !== "USD") {
    rows.push(srow("download", t("Download rates daily"), null, sw(p.fetch_rates, (v) => save({ fetch_rates: v }), t("Download rates daily"))));
    rows.push(srow("hash", t("Rate"), status, h("input", {
      class: "field num", type: "number", min: "0", step: "any", value: p.manual_rates?.[p.currency] || "", placeholder: downloaded ? downloaded.toFixed(4) : "—",
      oninput: (e) => {
        const v = parseFloat(e.target.value);
        const rates = { ...p.manual_rates };
        if (v > 0) rates[p.currency] = v; else delete rates[p.currency];
        save({ manual_rates: rates }, true);
      },
    })));
  }
  const fee = (id) => amountField(p.subscriptions?.[id] || 0, (v) => {
    const subs = { ...p.subscriptions };
    if (v > 0) subs[id] = v; else delete subs[id];
    save({ subscriptions: subs }, true);
  });
  return [
    group(t("Currency"), rows, t("Rates are the European Central Bank's, via frankfurter.dev, fetched once a day. Costs are still worked out in US dollars.")),
    group(t("Budget"), [
      srow("bell", t("Daily limit"), cur.code, amountField(p.daily_budget, (v) => save({ daily_budget: v }, true))),
      srow("bell", t("Monthly limit"), cur.code, amountField(p.monthly_budget, (v) => save({ monthly_budget: v }, true))),
    ], t("A notification when you get close to a limit and when you reach it, once a day or month. Leave empty for none.")),
    group(t("Plan fees"), [
      srow("card", "Claude", cur.code, fee("claude")),
      srow("card", "ChatGPT", cur.code, fee("codex")),
      srow("card", "Google AI", cur.code, fee("antigravity")),
    ], t("Monthly fees you pay. The cost box compares them with the API value of your usage.")),
  ];
}

function toolsPage() {
  const p = S.prefs;
  const sources = S.snapshot?.coverage?.sources || {};
  const files = S.snapshot?.coverage?.files || {};
  const rows = [["claude", "Claude Code"], ["codex", "Codex"], ["antigravity", "Antigravity"], ["gemini", "Gemini CLI"], ["copilot", "Copilot CLI"]].map(([id, name]) => {
    const state = sources[id];
    const problem = S.problems?.[id];
    const detail = problem ? h("span", { class: "bad" }, problem)
      : state === "ok" ? h("span", { class: "ok" }, t("Found · {n} log files", { n: files[id] || 0 }))
      : state === "partial" ? t("Found, some records skipped")
      : state === "missing" ? t("Not found on this computer")
      : state === "disabled" ? t("Off") : null;
    const row = srow(null, name, detail, sw(!p.disabled.includes(id), (v) => save({ disabled: v ? p.disabled.filter((x) => x !== id) : [...p.disabled, id] }), name));
    row.prepend(h("span", { class: "ico" }, mark(id, 16)));
    return row;
  });
  return [group(null, rows, t("Only the logs these tools write in your user folder are read. Turning one off skips its logs."))];
}

function trayPage() {
  const p = S.prefs;
  return [
    group(null, [
      srow("wave", t("Show character"), t("The Claude character works in the tray while a tool works and sleeps when it stops"), sw(p.character !== "none", (v) => save({ character: v ? "claude" : "none" }), t("Show character"))),
      srow("terminal", t("Show status words"), t("In the tooltip while a tool works"), sw(p.show_working_text !== false, (v) => save({ show_working_text: v }), t("Show status words"))),
      srow("clock", t("Show elapsed timer"), null, sw(Boolean(p.show_working_timer), (v) => save({ show_working_timer: v }), t("Show elapsed timer"))),
    ], t("Nothing runs while no tool works: the tray icon has no timer when idle.")),
  ];
}

// --- First run: four steps in the Settings window --------------------------------------------

function renderWelcome() {
  const p = S.prefs;
  const sources = S.snapshot?.coverage?.sources || {};
  const files = S.snapshot?.coverage?.files || {};
  const steps = [
    () => [
      h("div", { class: "hero" }, h("div", { style: "color:var(--ink2);font-size:12px" }, t("Today")), dotMatrix(`~${money(S.snapshot?.periods?.today?.cost || 0)}`, 7, 400)),
      h("h1", null, t("Welcome to Burnrate")),
      h("p", null, t("Burnrate reads the logs your AI coding tools already write and shows what the work would cost at API list prices, how many tokens it took and how much of your plan's limits is used. Nothing leaves this computer.")),
    ],
    () => [
      h("h1", null, t("Tools on this computer")),
      h("p", null, t("Only usage counters, model names, times and folder names are read; prompts and replies never are.")),
      h("div", { class: "group" }, ORDER.map((id) => {
        const found = sources[id] === "ok" || sources[id] === "partial";
        const row = srow(null, NAMES[id], found ? t("Found · {n} log files", { n: files[id] || 0 }) : t("Not found on this computer"),
          h("span", { class: found ? "ok" : "note" }, found ? "✓" : "—"));
        row.prepend(h("span", { class: "ico" }, mark(id, 16)));
        return row;
      })),
    ],
    () => [
      h("h1", null, t("Limits, measured here")),
      h("p", null, t("Codex and Antigravity limits come from their own logs. For Claude, Burnrate needs one line in Claude Code's settings: the status line passes it the limits.")),
      h("div", { class: "group" }, statusLineRow(),
        srow("globe", t("Live quota over the network"), t("Off by default"), sw(p.show_quotas, (v) => save({ show_quotas: v }), t("Live quota over the network")))),
    ],
    () => [
      h("h1", null, t("A few choices")),
      h("p", null, t("All of these stay in Settings.")),
      h("div", { class: "group" },
        srow("coin", t("Show costs in"), null, seg([["USD", "USD"], ["EUR", "EUR"], ["TRY", "TRY"]], p.currency, (v) => save({ currency: v }))),
        srow("bell", t("Daily limit"), currency().code, amountField(p.daily_budget, (v) => save({ daily_budget: v }, true))),
        srow("tray", t("Tooltip shows"), null, select(p.tray_text, [["today_cost", t("Today's cost")], ["week_cost", t("This week's cost")], ["today_tokens", t("Today's tokens")], ["none", t("Nothing")]], (v) => save({ tray_text: v }))),
        srow("power", t("Launch at login"), null, sw(p.launch_at_login, (v) => save({ launch_at_login: v }), t("Launch at login")))),
    ],
  ];
  const last = welcomeStep === steps.length - 1;
  const finish = () => {
    save({ welcome_done: true });
    page = "general";
    welcomeStep = 0;
    if (rt) call("CloseSettings"); else go("panel");
  };
  const el = $("settings");
  el.replaceChildren(h("div", { class: "welcome" },
    h("div", { class: "step" }, steps[welcomeStep]()),
    h("div", { class: "bottom" },
      h("div", { class: "pips" }, steps.map((_, i) => h("i", { class: i === welcomeStep ? "on" : "" }))),
      welcomeStep === 0 ? h("button", { class: "btn", onclick: finish }, t("Skip")) : h("button", { class: "btn", onclick: () => { welcomeStep--; renderSettings(); } }, t("Back")),
      h("button", { class: "btn accent", onclick: () => { if (last) finish(); else { welcomeStep++; renderSettings(); } } }, last ? t("Done") : t("Next")))));
  for (const s of el.querySelectorAll(".seg")) placeThumb(s, true);
}

// --- Views and state ------------------------------------------------------------------------

// Settings opens in its own window; in the website's tour, where there is one frame, it slides in.
function go(next, toPage) {
  $("menu").hidden = true;
  if (toPage) page = toPage;
  if (next === "settings" && rt && !settingsWindow) {
    call("OpenSettings", page);
    return;
  }
  view = next;
  const panel = $("panel");
  const settings = $("settings");
  settings.hidden = false;
  if (next === "settings") {
    renderSettings();
    panel.classList.add("left");
    settings.classList.remove("right");
  } else {
    panel.classList.remove("left");
    settings.classList.add("right");
    animateNext = true;
    renderPanel();
  }
}

function apply(state, fromSettings) {
  const langBefore = lang;
  const currencyBefore = S?.prefs?.currency;
  S = state;
  lang = state.language || "en";
  document.documentElement.lang = lang;
  if (period == null) period = S.prefs.default_period;
  if (!settingsWindow) renderPanel();
  if (view === "settings") {
    const ae = document.activeElement;
    const editing = ae && $("settings")?.contains(ae) && ae.tagName === "INPUT";
    const structureChanged = lang !== langBefore || currencyBefore !== S.prefs.currency;
    if (structureChanged || (!fromSettings && !editing) || page === "layout" || page === "limits") renderSettings();
  }
}

// Each time the panel shows: it drops in from the tray, on the working tool's tab if asked.
function opened() {
  const w = workingSession();
  if (S?.prefs?.open_on_tool && w && toolTabs().includes(w.provider)) tab = w.provider;
  animateNext = true;
  const root = $("root");
  if (!reduceMotion.matches) {
    root.classList.remove("opening");
    root.classList.add("closed");
    root.getBoundingClientRect();
    requestAnimationFrame(() => {
      root.classList.add("opening");
      root.classList.remove("closed");
    });
  }
  if (S) renderPanel();
}

document.addEventListener("keydown", (e) => {
  const ctrl = e.ctrlKey || e.metaKey;
  if (e.key === "Escape") {
    if (!$("menu").hidden) { $("menu").hidden = true; return; }
    if (settingsWindow) { if (page !== "welcome") call("CloseSettings"); } else if (view === "settings") go("panel"); else call("Hide");
  } else if (ctrl && e.key.toLowerCase() === "r") {
    e.preventDefault();
    call("Refresh");
  } else if (ctrl && e.key === ",") {
    e.preventDefault();
    go("settings", "general");
  } else if (ctrl && /^[1-4]$/.test(e.key) && view === "panel" && !settingsWindow) {
    e.preventDefault();
    const ids = ["overview", ...toolTabs()];
    if (ids[Number(e.key) - 1]) openTab(ids[Number(e.key) - 1]);
  }
});

if (settingsWindow) {
  document.body.classList.add("settings-window");
  $("settings").hidden = false;
} else {
  $("settings").classList.add("right");
  new ResizeObserver(() => { if (view === "settings") $("settings").classList.toggle("wide", $("settings").clientWidth >= 600); }).observe($("settings"));
}
setInterval(() => { if (S && view === "panel" && !settingsWindow && !document.hidden) renderPanel(); }, 60000);
if (rt) {
  rt.Events.On("state", (ev) => apply(ev.data));
  rt.Events.On("opened", () => opened());
  rt.Events.On("page", (ev) => { if (settingsWindow) { page = ev.data; renderSettings(); } });
}
window.__BURNRATE_APPLY__ = (st) => apply(st, false);
apply(await call("State"));
if (settingsWindow) renderSettings(); else opened();
