// The panel and its settings: the same content as the macOS menu bar panel, drawn from the state
// the Go side pushes (the core's snapshot, live sessions, limits and the preferences).

const reduceMotion = matchMedia("(prefers-reduced-motion: reduce)");

let rt = null;
const mock = window.__BURNRATE_MOCK__;
if (!mock) {
  try { rt = await import("/wails/runtime.js"); } catch { rt = null; }
}

const call = (name, ...args) => rt ? rt.Call.ByName(`main.App.${name}`, ...args) : Promise.resolve(mock?.[name]?.(...args));

let dict = {};
try { dict = await (await fetch("tr.json")).json(); } catch { dict = {}; }

let S = null;            // the latest State
let lang = "en";
let period = null;       // the period shown
let view = "panel";
let tab = "general";
const openTools = new Set();
let shownCost = 0;
let costTarget = 0;
let costFrame = 0;
let animateNext = true;  // bars and meters fill on opening and on a new period, not on every refresh
const openSessions = new Set();
let codeTimer = 0;
let updateState = { state: "idle" };

const $ = (id) => document.getElementById(id);
const t = (s, vars) => {
  let out = lang === "tr" && dict[s] ? dict[s] : s;
  for (const [k, v] of Object.entries(vars || {})) out = out.replaceAll(`{${k}}`, v);
  return out;
};

// --- Formatting -----------------------------------------------------------------------------

const SYMBOLS = { USD: "$", EUR: "€", TRY: "₺" };
const NAMES = { claude: "Claude", codex: "Codex", gemini: "Gemini CLI", antigravity: "Antigravity", copilot: "Copilot" };
const COLORS = { claude: "#ff8a5c", codex: "#9d8cff", antigravity: "#4fe3b8", gemini: "#6fb6ff", copilot: "#f2c14e" };
const PERIODS = { today: "Today", week: "Week", month: "Month", last30: "30d", year: "Year", all: "All" };
const WINDOW_NAMES = {
  session: "5-hour session", weekly: "Week", weekly_opus: "Week, Opus", weekly_sonnet: "Week, Sonnet",
  monthly: "Month", "gemini-5h": "Gemini, 5 hours", "gemini-weekly": "Gemini, week",
  "3p-5h": "Claude and GPT, 5 hours", "3p-weekly": "Claude and GPT, week",
};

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

const locale = () => (lang === "tr" ? "tr-TR" : "en-US");
const day = (iso) => new Date(`${iso}T12:00:00`);
const fmtDate = (d, opts) => new Intl.DateTimeFormat(locale(), opts).format(d);

// --- DOM helper -----------------------------------------------------------------------------

function h(tag, attrs, ...children) {
  const el = document.createElement(tag);
  for (const [k, v] of Object.entries(attrs || {})) {
    if (v == null || v === false) continue;
    if (k === "class") el.className = v;
    else if (k === "style") el.style.cssText = v;
    else if (k.startsWith("on")) el.addEventListener(k.slice(2), v);
    else el.setAttribute(k, v === true ? "" : v);
  }
  for (const c of children.flat()) {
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
  chev: "M6 4l4 4-4 4",
  coin: "M8 2.5a5.5 5.5 0 1 0 0 11 5.5 5.5 0 0 0 0-11zM8 5v6M6.3 6.3h2.6a1.2 1.2 0 0 1 0 2.4H7.1a1.2 1.2 0 0 0 0 2.4h2.6",
  tray: "M2 10h3l1 2h4l1-2h3M2 10l2-6h8l2 6v3H2z",
  people: "M6 7a2 2 0 1 0 0-4 2 2 0 0 0 0 4zM2 13c0-2 2-3.5 4-3.5s4 1.5 4 3.5M11 7.5a1.6 1.6 0 1 0 0-3.2M11.5 9.5c1.5.3 2.5 1.5 2.5 3.5",
  lock: "M4 7h8v6H4zM5.5 7V5a2.5 2.5 0 0 1 5 0v2",
  download: "M8 2.5v7.5M5 7.5L8 10.5l3-3M3 13h10",
  moon: "M13 9.5A5.5 5.5 0 1 1 6.5 3a4.5 4.5 0 0 0 6.5 6.5z",
  terminal: "M2 3h12v10H2zM4.5 6l2 2-2 2M8 10h3.5",
  clock: "M8 2.5a5.5 5.5 0 1 0 0 11 5.5 5.5 0 0 0 0-11zM8 5v3l2 1.5",
  hex: "M8 1.5l5.5 3.2v6.6L8 14.5l-5.5-3.2V4.7z",
  branch: "M5 3v10M11 3v3a3 3 0 0 1-3 3H5M5 3a1 1 0 1 0 0 .01M11 3a1 1 0 1 0 0 .01M5 13a1 1 0 1 0 0 .01",
  chart: "M3 13V8M6.5 13V4M10 13V7M13.5 13V3",
};

function icon(name, size = 13) {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  svg.setAttribute("viewBox", "0 0 16 16");
  svg.setAttribute("width", size);
  svg.setAttribute("height", size);
  svg.setAttribute("fill", "none");
  svg.setAttribute("stroke", "currentColor");
  svg.setAttribute("stroke-width", name === "more" ? "2.6" : "1.5");
  svg.setAttribute("stroke-linecap", "round");
  svg.setAttribute("stroke-linejoin", "round");
  const path = document.createElementNS("http://www.w3.org/2000/svg", "path");
  path.setAttribute("d", ICONS[name]);
  svg.append(path);
  return svg;
}

const dot = (id, size) => h("i", { class: "dot", style: `background:${COLORS[id] || "#999"}${size ? `;width:${size}px;height:${size}px` : ""}` });

// A glow card (glow-widgets): its own gradient, a 3D tilt toward the pointer and a sheen under it.
function glow(cls, ...children) {
  const el = h("div", { class: `glow ${cls} reveal` }, ...children, h("i", { class: "sheen" }));
  el.addEventListener("pointermove", (e) => {
    if (reduceMotion.matches || e.pointerType === "touch") return;
    const r = el.getBoundingClientRect();
    const x = (e.clientX - r.left) / r.width;
    const y = (e.clientY - r.top) / r.height;
    el.style.setProperty("--rx", `${((0.5 - y) * 6).toFixed(2)}deg`);
    el.style.setProperty("--ry", `${((x - 0.5) * 6).toFixed(2)}deg`);
    el.style.setProperty("--mx", `${(x * 100).toFixed(1)}%`);
    el.style.setProperty("--my", `${(y * 100).toFixed(1)}%`);
    el.style.setProperty("--hl", "1");
  });
  el.addEventListener("pointerleave", () => {
    el.style.setProperty("--rx", "0deg");
    el.style.setProperty("--ry", "0deg");
    el.style.setProperty("--hl", "0");
  });
  return el;
}

function tile(style, iconName, title, ...body) {
  return glow(`tile ${style}`, h("div", { class: "tile-title" }, icon(iconName, 12), title), ...body);
}

function meter(fraction, color, thick) {
  const w = `${Math.max(3, fraction * 100)}%`;
  return h("div", { class: `meter${thick ? " thick" : ""}` }, h("i", { style: `background:${color}`, "data-w": w }));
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
      out.push({ key, day: new Date(m), ...sum(months[key] || []) });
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
  const effective = start || fallbackStart;
  const first = effective ? day(effective) : today;
  return monthly * (Math.round((today - new Date(first.toDateString())) / 864e5) + 1) / 30.44;
}

// --- Panel ----------------------------------------------------------------------------------

function renderPanel() {
  const root = $("panel");
  const animate = animateNext && !reduceMotion.matches;
  const ids = periodIDs();
  if (!ids.includes(period)) period = ids.includes(S.prefs.default_period) ? S.prefs.default_period : "today";
  const snap = S.snapshot;
  const p = snap?.periods?.[period];
  const sections = [header(), picker(ids)];

  if (p) {
    const list = bars(period, snap.daily || []);
    sections.push(summary(p, snap, animate), stats(p, list, animate), chart(list), toolsTile(p, snap));
    if (S.prefs.show_quotas && S.quota) {
      const q = quotaTile(S.quota);
      if (q) sections.push(q);
    }
    if (S.prefs.show_projects && p.by_project?.length) sections.push(projectsTile(p));
    const monthly = Object.values(S.prefs.subscriptions || {}).reduce((a, b) => a + (b > 0 ? b : 0), 0);
    const fee = subscriptionFee(monthly, p.start, snap.daily?.[0]?.date);
    if (fee > 0) sections.push(valueRow(p.cost, fee));
  } else {
    sections.push(placeholder());
  }
  const sessions = sessionsTile();
  if (sessions) sections.push(sessions);
  if (S.prefs.show_coverage && snap?.coverage) {
    const c = coverageLine(snap.coverage);
    if (c) sections.push(c);
  }
  sections.push(footer());
  sections.forEach((el, i) => el.style.setProperty("--i", i));

  const stack = h("div", { class: `stack${animate ? "" : " shown grown"}` }, sections);
  const scroll = root.scrollTop;
  root.replaceChildren(stack);
  root.scrollTop = scroll;
  placeThumb(stack.querySelector(".picker"), !animate);
  drawLines(stack);
  startCode();
  if (animate) {
    stack.getBoundingClientRect();
    requestAnimationFrame(() => {
      stack.classList.add("shown", "grown");
      requestAnimationFrame(() => fillMeters(stack));
    });
  } else {
    fillMeters(stack, true);
  }
  animateNext = false;
  countTo(p ? p.cost : 0, animate);
}

function fillMeters(root, instant) {
  for (const i of root.querySelectorAll(".meter i, .shares i")) {
    if (instant) i.style.transition = "none";
    i.style.width = i.dataset.w;
  }
}

function picker(ids) {
  const box = h("div", { class: "picker reveal" }, h("div", { class: "thumb" }));
  for (const id of ids) {
    box.append(h("button", {
      class: id === period ? "on" : "",
      onclick: () => {
        if (id === period) return;
        period = id;
        animateNext = true;
        renderPanel();
      },
    }, t(PERIODS[id])));
  }
  return box;
}

function placeThumb(box, instant) {
  const on = box.querySelector("button.on");
  const thumb = box.querySelector(".thumb");
  if (!on) return;
  if (instant) thumb.style.transition = "none";
  requestAnimationFrame(() => {
    thumb.style.left = `${on.offsetLeft}px`;
    thumb.style.width = `${on.offsetWidth}px`;
  });
}

// The panel's top line: the wordmark, and a tiny editor typing code while an AI works.
function workingSession() {
  return (S.sessions || []).filter((x) => x.state === "working")
    .sort((a, b) => new Date(b.last_event_at || 0) - new Date(a.last_event_at || 0))[0];
}

function header() {
  const work = workingSession();
  const sub = work ? `${NAMES[work.provider] || work.provider} · ${work.project}`
    : fmtDate(new Date(), { weekday: "long", day: "numeric", month: "long" });
  return h("div", { class: "head reveal" },
    h("div", { style: "min-width:0" }, h("div", { class: "wordmark" }, "Burnrate"), h("div", { class: "sub" }, sub)),
    h("span", { class: "spacer" }),
    work ? codePill() : h("div", { class: "idle-pill" }, icon("moon", 11), t("Idle")));
}

// Made-up code the pill types (no prompt text is read): [text, class] pieces per line.
const CODE = [
  [["func ", "c-k"], ["burn", "c-f"], ["(tokens) {", ""]],
  [["  let ", "c-k"], ["rate", "c-f"], [" = spend / hr", ""]],
  [["  if ", "c-k"], ["rate", "c-f"], [" > ", ""], ["limit", "c-s"], [" {", ""]],
  [["    glow", "c-y"], ["(.", ""], ["neon", "c-s"], [")", ""]],
  [["  }", ""]],
  [["  return ", "c-k"], ["rate", "c-f"]],
  [["}", ""]],
  [["// vice city nights", "c-c"]],
];
const CODE_CPS = 18;
const codeLen = (line) => line.reduce((n, [text]) => n + text.length, 0);
const CODE_DUR = CODE.map((line) => codeLen(line) / CODE_CPS + 0.35);
const CODE_CYCLE = CODE_DUR.reduce((a, b) => a + b, 0);

function codeSpans(line, count) {
  const out = [];
  for (const [text, cls] of line) {
    if (count <= 0) break;
    const part = text.slice(0, count);
    count -= part.length;
    out.push(h("span", { class: cls || null }, part));
  }
  return out;
}

function codePill() {
  return h("div", { class: "code-pill", "aria-label": t("Working") },
    h("div", { class: "lights" }, ["var(--accent)", "var(--sunset)", "var(--aqua)"].map((c) => h("i", { style: `background:${c}` }))),
    h("div", { class: "code" }, h("div", { class: "prev", id: "code-prev" }), h("div", null, h("span", { id: "code-cur" }), h("i", { class: "caret" }))));
}

function codeFrame(seconds) {
  let left = seconds % CODE_CYCLE;
  let i = 0;
  while (left >= CODE_DUR[i]) { left -= CODE_DUR[i]; i = (i + 1) % CODE.length; }
  return { i, typed: Math.min(codeLen(CODE[i]), Math.floor(left * CODE_CPS)) };
}

// One timer types into whichever pill is on screen; it stops when there is none.
function startCode() {
  if (codeTimer) return;
  const tick = () => {
    const cur = $("code-cur");
    const prev = $("code-prev");
    if (!cur || !prev) { codeTimer = 0; return; }
    const f = codeFrame(reduceMotion.matches ? 0.9 : performance.now() / 1000);
    prev.replaceChildren(...codeSpans(CODE[(f.i + CODE.length - 1) % CODE.length], Infinity));
    cur.replaceChildren(...codeSpans(CODE[f.i], f.typed));
    codeTimer = reduceMotion.matches ? 0 : setTimeout(tick, 42);
  };
  tick();
}

// The total on a sunset card. With a budget, a sun climbs an arc as the money is spent.
function summary(p, snap, animate) {
  const budget = { today: S.prefs.daily_budget, month: S.prefs.monthly_budget }[period] || 0;
  const card = glow("summary sunset breathe",
    h("div", { class: "top" },
      h("div", { class: "big num", id: "cost" }, "~" + money(shownCost)),
      h("span", { class: "spacer" }),
      h("span", { class: "chip", title: t("Estimated from list prices, not a bill.") }, t("API equivalent"))));
  if (budget > 0) {
    const used = p.cost / budget;
    card.append(arc(Math.min(used, 1), used >= 1, animate),
      h("div", { class: "arc-labels num" },
        h("span", { class: `used${used >= 1 ? " over" : ""}` }, t("{p}% of budget", { p: Math.round(used * 100) })),
        h("span", { class: "limit" }, t("Limit {amount}", { amount: money(budget) }))));
  }
  if (p.forecast != null) { // month only: where the month ends at this pace
    card.append(h("div", {
      class: `forecast num${budget > 0 && p.forecast > budget ? " over" : ""}`,
      title: t("This month's cost so far, carried to the month's end at the same daily pace."),
    }, t("At this pace ≈ {amount} by month end", { amount: money(p.forecast) })));
  }
  if (snap.scan?.state === "scanning") {
    card.append(h("div", { class: "scanning num", style: "margin-top:6px" }, t("Scanning {p}%", { p: Math.round((snap.scan.progress || 0) * 100) })));
  }
  return card;
}

// glow-widgets' golden-hour arc: track, the spent part lit yellow to pink, a white sun on its tip.
const ARC = { p0: [6, 32], p1: [150, -18], p2: [294, 34] };
const lerp = (a, b, k) => [a[0] + (b[0] - a[0]) * k, a[1] + (b[1] - a[1]) * k];
const arcPoint = (k) => lerp(lerp(ARC.p0, ARC.p1, k), lerp(ARC.p1, ARC.p2, k), k);

function arc(target, over, animate) {
  const ns = "http://www.w3.org/2000/svg";
  const svg = document.createElementNS(ns, "svg");
  svg.setAttribute("viewBox", "0 0 300 36");
  svg.setAttribute("preserveAspectRatio", "none");
  const gid = `arc-${Math.random().toString(36).slice(2, 8)}`;
  svg.innerHTML = `<defs><linearGradient id="${gid}" x1="0" x2="1"><stop offset="0" stop-color="${over ? "#ff4d6d" : "#ffe98a"}"/>`
    + `<stop offset=".5" stop-color="${over ? "#ff4d6d" : "#ff7a2f"}"/><stop offset="1" stop-color="${over ? "#ff4d6d" : "#ff2d95"}"/></linearGradient></defs>`
    + `<path d="M${ARC.p0} Q${ARC.p1} ${ARC.p2}" fill="none" stroke="rgba(255,255,255,.16)" stroke-width="6" stroke-linecap="round" vector-effect="non-scaling-stroke"/>`
    + `<path class="lit" fill="none" stroke="url(#${gid})" stroke-width="6" stroke-linecap="round" vector-effect="non-scaling-stroke" style="filter:drop-shadow(0 0 5px rgba(255,122,47,.6))"/>`;
  const halo = h("i", { class: "halo" });
  const sun = h("i", { class: "sun" });
  const box = h("div", { class: "arc" }, halo, svg, sun);
  const place = (k) => {
    const [x, y] = arcPoint(k);
    const c = lerp(ARC.p0, ARC.p1, k);
    svg.querySelector(".lit").setAttribute("d", `M${ARC.p0} Q${c} ${x} ${y}`);
    for (const el of [sun, halo]) { el.style.left = `${x / 3}%`; el.style.top = `${(y / 36) * 100}%`; }
  };
  if (!animate || reduceMotion.matches) { place(target); return box; }
  place(0);
  const start = performance.now() + 200;
  const step = (now) => {
    const k = Math.min(1, Math.max(0, (now - start) / 1200));
    place(target * (1 - Math.pow(1 - k, 3)));
    if (k < 1 && box.isConnected !== false) requestAnimationFrame(step);
  };
  requestAnimationFrame(step);
  return box;
}

// Tokens with a line that draws itself, and active time with each tool's share of it.
function stats(p, list, animate) {
  const toks = list.map((b) => Object.values(b.tokens).reduce((a, c) => a + c, 0));
  const value = h("div", { class: "value num" }, tokens(animate ? 0 : p.tokens.total));
  if (animate) {
    const start = performance.now();
    const step = (now) => {
      const k = Math.min(1, (now - start) / 1100);
      value.textContent = tokens(Math.round(p.tokens.total * (1 - Math.pow(1 - k, 3))));
      if (k < 1) requestAnimationFrame(step);
    };
    requestAnimationFrame(step);
  }
  const totalActive = p.by_provider.reduce((a, x) => a + x.active_s, 0);
  const shares = h("div", { class: "shares" }, p.by_provider.map((x) =>
    h("i", { style: `background:${COLORS[x.id] || "#999"};box-shadow:0 0 5px ${COLORS[x.id] || "#999"}`,
      "data-w": `calc(${totalActive ? (x.active_s / totalActive) * 100 : 0}% - 2px)` })));
  const sessions = p.sessions === 1 ? t("{n} session", { n: 1 }) : t("{n} sessions", { n: p.sessions });
  return h("div", { class: "stats" },
    glow("stat mint", h("div", { class: "label" }, t("Tokens"), icon("hex", 11)), value,
      line("spark", toks, "#7cf5d2", true)),
    glow("stat coral", h("div", { class: "label" }, h("span", { class: "num" }, sessions), icon("clock", 11)),
      h("div", { class: "value num" }, duration(p.active_s)), shares));
}

// An svg filled in by drawLines once it has a size: a smooth line, optionally over a soft fill.
function line(cls, values, color, area) {
  const svg = document.createElementNS("http://www.w3.org/2000/svg", "svg");
  svg.setAttribute("class", cls);
  svg.dataset.values = JSON.stringify(values);
  svg.dataset.color = color;
  if (area) svg.dataset.area = "1";
  return svg;
}

function smoothPath(points) {
  let d = `M${points[0][0].toFixed(1)} ${points[0][1].toFixed(1)}`;
  for (let i = 1; i < points.length; i++) {
    const p0 = points[Math.max(i - 2, 0)], p1 = points[i - 1], p2 = points[i], p3 = points[Math.min(i + 1, points.length - 1)];
    const lo = Math.min(p1[1], p2[1]), hi = Math.max(p1[1], p2[1]);
    const clamp = (v) => Math.min(Math.max(v, lo), hi);
    d += ` C${(p1[0] + (p2[0] - p0[0]) / 6).toFixed(1)} ${clamp(p1[1] + (p2[1] - p0[1]) / 6).toFixed(1)}`
      + ` ${(p2[0] - (p3[0] - p1[0]) / 6).toFixed(1)} ${clamp(p2[1] - (p3[1] - p1[1]) / 6).toFixed(1)}`
      + ` ${p2[0].toFixed(1)} ${p2[1].toFixed(1)}`;
  }
  return d;
}

function drawLines(root) {
  for (const svg of root.querySelectorAll("svg[data-values]")) {
    const values = JSON.parse(svg.dataset.values);
    const w = svg.clientWidth, ht = svg.clientHeight;
    if (!w || !ht || values.length < 2) continue;
    // The trend line runs through the bar centres.
    const inset = svg.classList.contains("trend") ? (svg.parentElement.querySelector(".bar")?.offsetWidth || 0) / 2 : 0;
    const top = Math.max(...values, 1e-9);
    const pad = svg.dataset.area ? 2 : 0;
    const pts = values.map((v, i) => [inset + ((w - 2 * inset) * i) / (values.length - 1), ht - pad - (ht - 2 * pad) * (v / top)]);
    const d = smoothPath(pts);
    const id = `g-${Math.random().toString(36).slice(2, 8)}`;
    const c = svg.dataset.color;
    svg.setAttribute("viewBox", `0 0 ${w} ${ht}`);
    svg.innerHTML = (svg.dataset.area
      ? `<defs><linearGradient id="${id}" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="${c}" stop-opacity=".32"/><stop offset="1" stop-color="${c}" stop-opacity="0"/></linearGradient></defs>`
        + `<path class="area" d="${d} L${pts[pts.length - 1][0]} ${ht} L${pts[0][0]} ${ht} Z" fill="url(#${id})"/>`
      : "") + `<path class="line" d="${d}" pathLength="1" stroke="${c}" style="filter:drop-shadow(0 0 4px ${c})"/>`;
  }
}

function countTo(target, animate) {
  cancelAnimationFrame(costFrame);
  const from = animate ? 0 : shownCost;
  costTarget = target;
  const dur = animate ? 800 : 500;
  const start = performance.now();
  const step = (now) => {
    const k = Math.min(1, (now - start) / dur);
    shownCost = from + (costTarget - from) * (1 - Math.pow(1 - k, 3));
    const el = $("cost");
    if (el) el.textContent = "~" + money(shownCost);
    if (k < 1) costFrame = requestAnimationFrame(step);
  };
  if (from === target || reduceMotion.matches) {
    shownCost = target;
    const el = $("cost");
    if (el) el.textContent = "~" + money(target);
    return;
  }
  costFrame = requestAnimationFrame(step);
}

function chart(list) {
  const peak = Math.max(...list.map((b) => Object.values(b.costs).reduce((a, c) => a + c, 0)), 0);
  const readout = h("div", { class: "readout num" });
  const monthly = list[0]?.key.length === 7;
  const axis = () => {
    if (!list.length) return "";
    const opts = monthly ? { month: "short", year: "2-digit" } : { day: "numeric", month: "short" };
    return `${fmtDate(list[0].day, opts)}  —  ${fmtDate(list[list.length - 1].day, opts)}`;
  };
  readout.textContent = axis();
  const box = h("div", { class: "chart", onmouseleave: () => { readout.textContent = axis(); } });
  const spread = 0.6 / Math.max(1, list.length);
  list.forEach((b, i) => {
    const total = Object.values(b.costs).reduce((a, c) => a + c, 0);
    const bar = h("div", { class: `bar${total > 0 ? "" : " empty"}`, style: `--d:${(i * spread).toFixed(3)}s` });
    if (total > 0 && peak > 0) {
      const height = Math.max(3, (total / peak) * 100);
      bar.style.height = `${height}%`;
      for (const id of ["claude", "codex", "gemini", "antigravity", "copilot"]) {
        const c = b.costs[id] || 0;
        if (c > 0) bar.append(h("span", { style: `height:${(c / total) * 100}%;background:${COLORS[id]}` }));
      }
    }
    bar.addEventListener("mouseenter", () => {
      const when = monthly ? fmtDate(b.day, { month: "long", year: "numeric" }) : fmtDate(b.day, { weekday: "short", day: "numeric", month: "short" });
      const toks = Object.values(b.tokens).reduce((a, c) => a + c, 0);
      readout.textContent = `${when}   ~${money(total)} · ${tokens(toks)}`;
    });
    box.append(bar);
  });
  const totals = list.map((b) => Object.values(b.costs).reduce((a, c) => a + c, 0));
  const trend = line("trend", totals, "#5ce1e6", false);
  const monthlyLabel = monthly ? t("Monthly") : t("Daily");
  return tile("ocean", "chart", [t("Spend"), h("span", { class: "chip count" }, monthlyLabel)],
    h("div", { class: "chart-wrap" }, box, trend), readout);
}

function toolsTile(p, snap) {
  const expandable = S.prefs.show_provider_details;
  const last30 = expandable && period !== "last30" ? snap.periods.last30 : null;
  const unpriced = snap.coverage?.unpriced_models || [];
  const rows = h("div", { class: "rows" });
  for (const x of p.by_provider) {
    const cost = x.cost === 0 && x.unpriced_tokens > 0 ? t("no price") : "~" + money(x.cost) + (x.unpriced_tokens > 0 ? "+" : "");
    const wrap = h("div", { class: openTools.has(x.id) ? "open" : "" });
    const head = h("div", {
      class: `row${expandable ? " clickable" : ""}`,
      title: x.top_model ? t("Top model: {m}", { m: x.top_model }) : null,
      onclick: () => {
        if (!expandable) return;
        openTools.has(x.id) ? openTools.delete(x.id) : openTools.add(x.id);
        wrap.classList.toggle("open");
      },
    },
    dot(x.id), h("span", { class: "name" }, NAMES[x.id] || x.id),
    expandable ? h("span", { class: "chev" }, icon("chev", 9)) : null,
    h("span", { class: "value num" }, cost),
    h("span", { class: "muted w46 num" }, tokens(x.tokens.total)),
    h("span", { class: "muted w58 num" }, duration(x.active_s)));
    wrap.append(head, meter(x.share, COLORS[x.id]));
    if (expandable) {
      const l30 = last30?.by_provider?.find((y) => y.id === x.id);
      const pair = (a, b) => h("div", { class: "pair" }, h("b", null, a), h("span", { class: "num" }, b));
      wrap.append(h("div", { class: "detail" }, h("div", null,
        pair(t("Input"), tokens(x.tokens.input)), pair(t("Output"), tokens(x.tokens.output)),
        pair(t("Cache read"), tokens(x.tokens.cache_read)), pair(t("Cache write"), tokens(x.tokens.cache_write)),
        pair(t("Sessions"), x.sessions), pair(t("Top model"), x.top_model || "—"),
        l30 ? [pair(t("30 days"), "~" + money(l30.cost)), pair(t("Tokens"), tokens(l30.tokens.total))] : null)));
    }
    rows.append(wrap);
  }
  if (!p.by_provider.length) rows.append(h("div", { class: "note" }, t("No usage in this period.")));
  if (unpriced.length) rows.append(h("div", { class: "note" }, t("No price yet for {models}; counted as tokens only.", { models: unpriced.join(", ") })));
  return tile("dusk", "stack", t("Tools"), rows);
}

function quotaProblem(p) {
  if (p.state === "expired") return t("sign-in expired; using the tool renews it");
  if (p.state === "limited") return t("asked to wait; trying again later");
  return p.error || t("could not be read");
}

function resetText(when) {
  const seconds = (new Date(when) - Date.now()) / 1000;
  if (seconds <= 0) return t("resetting");
  if (seconds > 2 * 86400) {
    const d = new Date(when);
    return t("resets {day}", { day: `${fmtDate(d, { weekday: "short" })} ${d.getDate()}` });
  }
  return t("resets in {t}", { t: duration(Math.max(seconds, 60)) });
}

function quotaTile(report) {
  const rows = h("div", { class: "rows" });
  let any = false;
  for (const p of report.providers || []) {
    const windows = (p.windows || []).filter((w) => w.used_percent > 0 || w.resets_at);
    if (!windows.length) {
      if (p.state !== "ok" && p.state !== "missing") {
        rows.append(h("div", { class: "note" }, `${NAMES[p.id] || p.id}: ${quotaProblem(p)}`));
        any = true;
      }
      continue;
    }
    any = true;
    rows.append(h("div", { class: "row" }, dot(p.id), h("span", { class: "name" }, NAMES[p.id] || p.id),
      p.plan ? h("span", { class: "chip" }, p.plan[0].toUpperCase() + p.plan.slice(1)) : null,
      p.state !== "ok" ? h("span", { class: "note", title: quotaProblem(p) }, "↻") : null));
    for (const w of windows) {
      const over = w.used_percent >= 90;
      rows.append(h("div", null,
        h("div", { class: "row" },
          h("span", { class: "caption" }, WINDOW_NAMES[w.id] ? t(WINDOW_NAMES[w.id]) : w.label),
          h("span", { class: "spacer" }),
          w.resets_at ? h("span", { class: "note" }, resetText(w.resets_at)) : null,
          h("span", { class: "num", style: `width:38px;text-align:right;font-weight:600;${over ? "color:var(--over)" : ""}` }, `${Math.round(w.used_percent)}%`)),
        meter(w.used_percent / 100, over ? "var(--over)" : COLORS[p.id], true)));
    }
  }
  return any ? tile("coral", "gauge", t("Limits"), rows) : null;
}

function projectsTile(p) {
  const rows = h("div", { class: "rows" });
  for (const x of p.by_project.slice(0, 5)) {
    const cost = x.cost === 0 && x.unpriced_tokens > 0 ? t("no price") : "~" + money(x.cost) + (x.unpriced_tokens > 0 ? "+" : "");
    rows.append(h("div", { class: "row" },
      h("span", { class: "dots" }, x.providers.map((id) => dot(id))),
      h("span", { class: "name" }, x.name),
      h("span", { class: "value num" }, cost),
      h("span", { class: "muted w46 num" }, tokens(x.tokens))));
  }
  return tile("mint", "folder", t("Projects"), rows);
}

function valueRow(cost, fee) {
  const m = cost / fee;
  let mult = m >= 10 ? m.toFixed(0) : m.toFixed(1);
  if (lang === "tr") mult = mult.replace(".", ",");
  return glow("value-row sunset", icon("card", 12), t("Plans {fee} → {m}× value", { fee: money(fee), m: mult }));
}

function placeholder() {
  const problem = S.problems?.core;
  return h("div", { class: "placeholder reveal" },
    h("div", { class: `big-icon${problem ? "" : " pulse"}` }, icon(problem ? "lock" : "doc", 28)),
    h("div", null, problem || t("Reading your logs…")));
}

// Open sessions, as in Claude Status Bar: working first, then the ones waiting for you (listed for
// 10 minutes). A row opens to show the tool and its times. No prompt text is read.
function clientLabel(x) {
  const c = (x.client || "").toLowerCase();
  if (!c) return NAMES[x.provider] || x.provider;
  if (c === "cli") return "CLI";
  for (const [k, v] of [["vscode", "VS Code"], ["jetbrains", "JetBrains"], ["desktop", "Desktop"], ["sdk", "SDK"], ["web", "Web"]]) {
    if (c.includes(k)) return v;
  }
  const rest = c.replace("claude-", "");
  return rest[0].toUpperCase() + rest.slice(1);
}

function sessionsTile() {
  const working = (x) => x.state === "working";
  const list = [...(S.sessions || [])].sort((a, b) => working(a) !== working(b) ? (working(a) ? -1 : 1)
    : new Date(b.last_event_at || 0) - new Date(a.last_event_at || 0));
  if (!list.length) return null;
  const rel = new Intl.RelativeTimeFormat(lang, { numeric: "auto" });
  const pair = (a, b) => h("div", { class: "pair" }, h("b", null, a), h("span", { class: "num" }, b));
  const rows = h("div", { class: "rows" });
  for (const x of list.slice(0, 6)) {
    const id = `${x.provider}/${x.project}/${x.started_at}`;
    const on = working(x);
    const last = new Date(x.last_event_at || x.started_at);
    const elapsed = duration(Math.max(0, (Date.now() - new Date(on ? x.started_at : last)) / 1000));
    const wrap = h("div", { class: openSessions.has(id) ? "open" : "" });
    wrap.append(h("div", {
      class: "row clickable session",
      onclick: () => {
        openSessions.has(id) ? openSessions.delete(id) : openSessions.add(id);
        wrap.classList.toggle("open");
      },
    },
    h("span", { class: "chev" }, icon("chev", 9)),
    h("span", { class: `sdot${on ? " on" : ""}`, style: `--c:${COLORS[x.provider] || "#999"}`, title: on ? t("Working") : t("Idle") }),
    h("span", { class: "name" }, x.project),
    x.branch ? h("span", { class: "branch" }, "·", icon("branch", 9), x.branch) : null,
    h("span", { class: "spacer" }),
    h("span", { class: `chip${on ? " live" : ""}` }, clientLabel(x)),
    h("span", { class: "num", style: `white-space:nowrap;font-weight:600;${on ? "" : "color:var(--secondary)"}` },
      on ? elapsed : t("idle {t}", { t: elapsed }))),
    h("div", { class: "detail" }, h("div", { class: "sdetail" },
      pair(t("Tool"), NAMES[x.provider] || x.provider),
      pair(t("Started"), fmtDate(new Date(x.started_at), { hour: "2-digit", minute: "2-digit" })),
      pair(t("Last activity"), rel.format(-Math.round((Date.now() - last) / 60000), "minute")))));
    rows.append(wrap);
  }
  return tile("night", "terminal", [t("Sessions"), h("span", { class: "chip count" }, list.length)], rows);
}

function coverageLine(c) {
  const parts = ["claude", "codex", "gemini", "antigravity", "copilot"].flatMap((id) => {
    const n = c.files?.[id] || 0;
    if (!n) return [];
    const skipped = c.skipped?.[id] || 0;
    return [`${NAMES[id]} ${n}${skipped ? ` (−${skipped})` : ""}`];
  });
  return parts.length ? h("div", { class: "coverage reveal" }, icon("doc", 11), t("Log files: {list}", { list: parts.join(" · ") })) : null;
}

function footer() {
  const updated = S.updated ? t("Updated {t}", { t: fmtDate(new Date(S.updated), { hour: "2-digit", minute: "2-digit", second: "2-digit" }) }) : "";
  const refresh = h("button", {
    class: "icon-btn", title: t("Refresh"),
    onclick: (e) => {
      const b = e.currentTarget;
      b.classList.remove("spin");
      b.getBoundingClientRect();
      b.classList.add("spin");
      call("Refresh");
    },
  }, icon("refresh", 14));
  return h("div", { class: "footer reveal" },
    h("span", { class: "num" }, updated), h("span", { class: "spacer" }), refresh,
    h("button", { class: "icon-btn", title: t("Settings"), onclick: () => go("settings") }, icon("gear", 14)),
    h("button", { class: "icon-btn", title: t("More"), onclick: toggleMenu }, icon("more", 14)));
}

function toggleMenu(e) {
  e.stopPropagation();
  const menu = $("menu");
  if (!menu.hidden) { menu.hidden = true; return; }
  const item = (label, fn) => h("button", { role: "menuitem", onclick: () => { menu.hidden = true; fn(); } }, label);
  menu.replaceChildren(
    item(t("Export CSV…"), () => call("Export", "csv")),
    item(t("Export JSON…"), () => call("Export", "json")),
    h("hr"),
    item(t("Quit Burnrate"), () => call("Quit")));
  menu.hidden = false;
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

const sw = (on, onChange) => h("button", {
  class: `switch${on ? " on" : ""}`, role: "switch", "aria-checked": String(on),
  onclick: (e) => { const b = e.currentTarget; const v = !b.classList.contains("on"); b.classList.toggle("on", v); b.setAttribute("aria-checked", String(v)); onChange(v); },
});

function pills(value, options, onChange, wrap) {
  const box = h("div", { class: `pills${wrap ? " wrap" : ""}` });
  for (const [v, label] of options) {
    box.append(h("button", {
      class: v === value ? "on" : "",
      onclick: (e) => { for (const b of box.children) b.classList.toggle("on", b === e.currentTarget); onChange(v); },
    }, label));
  }
  return box;
}

function select(value, options, onChange) {
  const el = h("select", { onchange: (e) => onChange(e.target.value) });
  for (const [v, label] of options) el.append(h("option", { value: v, selected: v === value }, label));
  return el;
}

const srow = (label, control, detail) => h("div", { class: "srow" }, h("div", { class: "label" }, label, detail ? h("small", null, detail) : null), control);

function card(iconName, title, rows, foot) {
  return h("div", { class: "reveal" },
    h("div", { class: "card-title" }, icon(iconName, 12), title),
    h("div", { class: "card group" }, rows),
    foot ? h("div", { class: "card-foot" }, foot) : null);
}

// A field showing a USD amount in the chosen currency.
function amountField(usd, onChange) {
  const cur = currency();
  const shown = usd > 0 ? Math.round(usd * cur.rate * 100) / 100 : "";
  return h("input", {
    class: "field num", type: "number", min: "0", step: "any", value: shown, placeholder: "—",
    "aria-label": cur.code,
    oninput: (e) => { const v = parseFloat(e.target.value); onChange(v > 0 ? v / cur.rate : 0); },
  });
}

const TABS = [["general", "General"], ["panel", "Panel"], ["money", "Money"], ["providers", "Providers"]];

function renderSettings(animate) {
  const p = S.prefs;
  const tabs = h("div", { class: "picker tabs" }, h("div", { class: "thumb" }));
  for (const [id, label] of TABS) {
    tabs.append(h("button", { class: id === tab ? "on" : "", onclick: () => { tab = id; renderSettings(true); } }, t(label)));
  }
  const body = { general: generalTab, panel: panelTab, money: moneyTab, providers: providersTab }[tab](p);
  body.forEach((el, i) => el.style.setProperty("--i", i + 1));
  const stack = h("div", { class: `stack${animate && !reduceMotion.matches ? "" : " shown"}` },
    h("div", { class: "s-head" },
      h("button", { class: "icon-btn", title: t("Back"), onclick: () => go("panel") }, icon("back", 15)),
      h("h1", null, t("Settings"))),
    tabs, body);
  const root = $("settings");
  root.replaceChildren(stack);
  placeThumb(tabs, !animate);
  if (animate && !reduceMotion.matches) {
    stack.getBoundingClientRect();
    requestAnimationFrame(() => stack.classList.add("shown"));
  }
}

function checkUpdate() {
  if (updateState.state === "checking") return;
  updateState = { state: "checking" };
  if (view === "settings" && tab === "general") renderSettings(false);
  Promise.resolve(call("CheckUpdate")).then((res) => {
    updateState = res && res.state ? res : { state: "failed" };
    if (view === "settings" && tab === "general") renderSettings(false);
  }).catch(() => {
    updateState = { state: "failed" };
    if (view === "settings" && tab === "general") renderSettings(false);
  });
}

function updatesCard() {
  const u = updateState;
  let detail = null;
  let control;
  if (u.state === "checking") {
    detail = t("Checking…");
    control = h("button", { class: "btn", disabled: true }, t("Checking…"));
  } else if (u.state === "up_to_date") {
    detail = h("span", { class: "status-ok" }, t("You have the latest version."));
    control = h("button", { class: "btn", onclick: checkUpdate }, t("Check again"));
  } else if (u.state === "available") {
    detail = h("span", { class: "status-accent" }, t("Version {v} is available", { v: u.version }));
    control = h("div", { class: "btn-row" },
      h("button", { class: "btn accent", onclick: () => call("OpenURL", u.download_url || u.page_url) }, t("Download")),
      h("button", { class: "btn", onclick: checkUpdate }, t("Check again")));
  } else if (u.state === "failed") {
    detail = h("span", { class: "status-bad" }, t("Could not check for updates."));
    control = h("button", { class: "btn", onclick: checkUpdate }, t("Try again"));
  } else {
    control = h("button", { class: "btn", onclick: checkUpdate }, t("Check for updates"));
  }
  return card("download", t("Updates"), [
    srow(t("Version {v}", { v: S.version }), control, detail),
  ], t("Checks GitHub Releases only when you click."));
}

function generalTab(p) {
  const periods = periodIDs().map((id) => [id, t(PERIODS[id])]);
  return [
    card("gear", t("General"), [
      srow(t("Language"), pills(p.language, [["system", t("System")], ["en", "English"], ["tr", "Türkçe"]], (v) => save({ language: v }))),
      srow(t("Opens on"), select(p.default_period, periods, (v) => { period = v; save({ default_period: v }); })),
      srow(t("Launch at login"), sw(p.launch_at_login, (v) => save({ launch_at_login: v }))),
      srow(t("Sound"), select(p.sound, [["off", t("Off")], ["every_turn", t("Every finished turn")], ["long_turns", t("Turns over 2 minutes")]], (v) => save({ sound: v }))),
    ]),
    card("tray", t("Tray"), [
      srow(t("Show character"), sw(p.character !== "none", (v) => save({ character: v ? "claude" : "none" }))),
      srow(t("Show status words"), sw(p.show_working_text !== false, (v) => save({ show_working_text: v }))),
      srow(t("Show elapsed timer"), sw(Boolean(p.show_working_timer), (v) => save({ show_working_timer: v }))),
      srow(t("Tooltip shows"), select(p.tray_text, [["today_cost", t("Today's cost")], ["week_cost", t("This week's cost")], ["today_tokens", t("Today's tokens")], ["none", t("Nothing")]], (v) => save({ tray_text: v }))),
    ]),
    card("refresh", t("Prices"), [
      srow(t("Refresh prices online"), sw(p.refresh_prices, (v) => save({ refresh_prices: v })), t("models.dev, once a day")),
    ], t("Costs are worked out from list prices for API use. With this off, the copy shipped with the app is used.")),
    updatesCard(),
    h("div", { class: "about reveal" }, `Burnrate ${S.version} · ${t("Logs are only read, never changed.")}`),
  ];
}

function panelTab(p) {
  const extra = (key, title, detail) => srow(title, sw(p[key], (v) => { if (key === "show_last30" && !v && period === "last30") period = "today"; save({ [key]: v }); }), detail);
  return [
    card("stack", t("Extra sections"), [
      extra("show_provider_details", t("Tool details"), t("Click a tool for tokens, sessions and 30 days")),
      extra("show_projects", t("Projects"), t("The period's most expensive folders")),
      extra("show_last30", t("30-day period"), t("Adds 30d to the period picker")),
      extra("show_coverage", t("Log files"), t("How many files each tool has")),
    ], t("All off by default, so the panel stays simple.")),
    card("gauge", t("Limits"), [
      srow(t("Show subscription limits"), sw(p.show_quotas, (v) => save({ show_quotas: v }))),
    ], t("Limits are not in the logs, so this is the one part that goes online. It reads the sign-in Claude Code (.credentials.json) and Codex (auth.json) saved, without changing or keeping it, and sends it only to their own usage endpoints, api.anthropic.com and chatgpt.com. Antigravity is asked through its CLI (agy /usage), only when its Google sign-in is saved.")),
  ];
}

function moneyTab(p) {
  const cur = currency();
  const downloaded = S.snapshot?.fx?.rates?.[p.currency];
  let status = t("No rate yet: costs stay in USD");
  if (p.manual_rates?.[p.currency] > 0) status = t("Typed in by hand");
  else if (downloaded) status = t("1 USD = {rate} {code} · {date}", { rate: downloaded.toFixed(2), code: p.currency, date: S.snapshot.fx.date });
  const rows = [srow(t("Show costs in"), pills(p.currency, [["USD", "USD"], ["EUR", "EUR"], ["TRY", "TRY"]], (v) => { save({ currency: v }); }))];
  if (p.currency !== "USD") {
    rows.push(srow(t("Download rates daily"), sw(p.fetch_rates, (v) => save({ fetch_rates: v }))));
    rows.push(srow(t("Rate"), h("input", {
      class: "field num", type: "number", min: "0", step: "any",
      value: p.manual_rates?.[p.currency] || "", placeholder: downloaded ? downloaded.toFixed(4) : "—",
      oninput: (e) => {
        const v = parseFloat(e.target.value);
        const rates = { ...p.manual_rates };
        if (v > 0) rates[p.currency] = v; else delete rates[p.currency];
        save({ manual_rates: rates }, true);
      },
    }), status));
  }
  const plans = [["claude", "Claude"], ["codex", "ChatGPT"], ["antigravity", "Google AI"]];
  return [
    card("coin", t("Currency"), rows, t("Rates are the European Central Bank's, via frankfurter.dev, fetched once a day. Costs are still worked out in US dollars.")),
    card("gauge", t("Budget"), [
      srow(t("Daily limit"), amountField(p.daily_budget, (v) => save({ daily_budget: v }, true)), cur.code),
      srow(t("Monthly limit"), amountField(p.monthly_budget, (v) => save({ monthly_budget: v }, true)), cur.code),
    ], t("A notification when you get close to a limit and when you reach it, once a day or month. Leave empty for none.")),
    card("card", t("Plans"), plans.map(([id, name]) => srow(name, amountField(p.subscriptions?.[id] || 0, (v) => {
      const subs = { ...p.subscriptions };
      if (v > 0) subs[id] = v; else delete subs[id];
      save({ subscriptions: subs }, true);
    }), cur.code)), t("Monthly fees you pay. The panel compares them with the API value of your usage.")),
  ];
}

function providersTab(p) {
  const sources = S.snapshot?.coverage?.sources || {};
  const rows = [["claude", "Claude Code"], ["codex", "Codex"], ["gemini", "Gemini CLI"], ["antigravity", "Antigravity"], ["copilot", "Copilot"]].map(([id, name]) => {
    const state = sources[id];
    const problem = S.problems?.[id];
    const detail = problem ? h("span", { class: "status-bad" }, problem)
      : state === "ok" ? h("span", { class: "status-ok" }, t("Found"))
      : state === "partial" ? t("Found, some records skipped")
      : state === "missing" ? t("Not found on this computer")
      : state === "disabled" ? t("Off") : null;
    return srow(h("span", { class: "row", style: "gap:7px" }, dot(id), name),
      sw(!p.disabled.includes(id), (v) => save({ disabled: v ? p.disabled.filter((x) => x !== id) : [...p.disabled, id] })), detail);
  });
  return [card("people", t("Tools"), rows, t("Only the logs these tools write in your user folder are read. Turning one off skips its logs."))];
}

// --- Views and state ------------------------------------------------------------------------

function go(next) {
  view = next;
  $("menu").hidden = true;
  const panel = $("panel");
  const settings = $("settings");
  settings.hidden = false;
  if (next === "settings") {
    renderSettings(true);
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
  renderPanel();
  if (view === "settings") {
    const ae = document.activeElement;
    const editing = ae && $("settings")?.contains(ae) && (ae.tagName === "INPUT" || ae.tagName === "SELECT");
    const structureChanged = lang !== langBefore || currencyBefore !== S.prefs.currency;
    if (structureChanged || (!fromSettings && !editing)) {
      renderSettings(false);
    }
  }
}

// Each time the window shows: the drop from the tray and the growing bars.
function opened() {
  const root = $("root");
  if (reduceMotion.matches) return;
  root.classList.remove("opening");
  root.classList.add("closed");
  root.getBoundingClientRect();
  requestAnimationFrame(() => {
    root.classList.add("opening");
    root.classList.remove("closed");
  });
  animateNext = true;
  if (S) renderPanel();
}

document.addEventListener("keydown", (e) => {
  if (e.key === "Escape") {
    if (view === "settings") go("panel"); else call("Hide");
  } else if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === "r") {
    e.preventDefault();
    call("Refresh");
  } else if ((e.ctrlKey || e.metaKey) && e.key === ",") {
    e.preventDefault();
    go("settings");
  }
});

$("settings").classList.add("right");
if (rt) {
  rt.Events.On("state", (ev) => apply(ev.data));
  rt.Events.On("opened", () => opened());
  rt.Events.On("view", (ev) => { if (ev.data !== view) go(ev.data); });
}
window.__BURNRATE_APPLY__ = (st) => apply(st, false);
apply(await call("State"));
opened();
