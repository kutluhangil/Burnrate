// The panel and its settings: the same content as the macOS menu bar panel, drawn from the state
// the Go side pushes (the core's snapshot, live sessions, limits and the preferences).

const reduceMotion = matchMedia("(prefers-reduced-motion: reduce)");

let rt = null;
const mock = window.__USAGEAI_MOCK__;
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
let updateState = { state: "idle" };

const $ = (id) => document.getElementById(id);
const t = (s, vars) => {
  let out = lang === "tr" && dict[s] ? dict[s] : s;
  for (const [k, v] of Object.entries(vars || {})) out = out.replaceAll(`{${k}}`, v);
  return out;
};

// --- Formatting -----------------------------------------------------------------------------

const SYMBOLS = { USD: "$", EUR: "€", TRY: "₺" };
const NAMES = { claude: "Claude", codex: "Codex", gemini: "Gemini CLI", antigravity: "Antigravity" };
const COLORS = { claude: "#d97757", codex: "#7a8cff", antigravity: "#5fbf7a", gemini: "#6ba8ff" };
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

function tile(iconName, title, ...body) {
  return h("div", { class: "tile reveal" }, h("div", { class: "tile-title" }, icon(iconName, 12), title), ...body);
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
  const sections = [picker(ids)];

  if (p) {
    sections.push(summary(p, snap), chart(snap), toolsTile(p, snap));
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
  const live = liveRow();
  if (live) sections.push(live);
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
  for (const i of root.querySelectorAll(".meter i")) {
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

function summary(p, snap) {
  const chips = h("div", { class: "chips" },
    h("span", { class: "chip num" }, `${tokens(p.tokens.total)} ${t("tokens")}`),
    h("span", { class: "chip num" }, duration(p.active_s)),
    h("span", { class: "chip num" }, p.sessions === 1 ? t("{n} session", { n: 1 }) : t("{n} sessions", { n: p.sessions })));
  const budget = { today: S.prefs.daily_budget, month: S.prefs.monthly_budget }[period] || 0;
  if (budget > 0) {
    const used = p.cost / budget;
    chips.append(h("span", {
      class: `chip num${used >= 1 ? " over" : used >= 0.8 ? " warn" : ""}`,
      title: t("Limit {amount}", { amount: money(budget) }),
    }, t("{p}% of budget", { p: Math.round(used * 100) })));
  }
  if (snap.scan?.state === "scanning") {
    chips.append(h("span", { class: "spacer" }), h("span", { class: "scanning num" }, t("Scanning {p}%", { p: Math.round((snap.scan.progress || 0) * 100) })));
  }
  return h("div", { class: "summary reveal" },
    h("div", { class: "top" },
      h("div", { class: "big num", id: "cost" }, "~" + money(shownCost)),
      h("span", { class: "spacer" }),
      h("span", { class: "chip", title: t("Estimated from list prices, not a bill.") }, t("API equivalent"))),
    chips);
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

function chart(snap) {
  const list = bars(period, snap.daily || []);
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
      for (const id of ["claude", "codex", "gemini", "antigravity"]) {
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
  return h("div", { class: "tile reveal" }, box, readout);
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
  return tile("stack", t("Tools"), rows);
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
  return any ? tile("gauge", t("Limits"), rows) : null;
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
  return tile("folder", t("Projects"), rows);
}

function valueRow(cost, fee) {
  const m = cost / fee;
  let mult = m >= 10 ? m.toFixed(0) : m.toFixed(1);
  if (lang === "tr") mult = mult.replace(".", ",");
  return h("div", { class: "tile reveal value-row" }, icon("card", 12), t("Plans {fee} → {m}× value", { fee: money(fee), m: mult }));
}

function placeholder() {
  const problem = S.problems?.core;
  return h("div", { class: "placeholder reveal" },
    h("div", { class: `big-icon${problem ? "" : " pulse"}` }, icon(problem ? "lock" : "doc", 28)),
    h("div", null, problem || t("Reading your logs…")));
}

function liveRow() {
  const working = (S.sessions || []).filter((s) => s.state === "working").slice(0, 3);
  if (!working.length) return null;
  return h("div", { class: "live reveal" }, working.map((x) => h("div", { class: "row" },
    h("span", { class: "pulse" }, dot(x.provider, 6)),
    h("span", { class: "note" }, t("Now")),
    h("span", { class: "name" }, NAMES[x.provider] || x.provider),
    h("span", { class: "caption", style: "overflow:hidden;text-overflow:ellipsis;white-space:nowrap" }, "· " + x.project),
    h("span", { class: "value note num" }, duration(Math.max(0, (Date.now() - new Date(x.started_at)) / 1000))))));
}

function coverageLine(c) {
  const parts = ["claude", "codex", "gemini", "antigravity"].flatMap((id) => {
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
    item(t("Quit UsageAI Bar"), () => call("Quit")));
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
      srow(t("Character"), pills(p.character, [
        ["auto", t("Auto")],
        ["bit", "Bit"],
        ["unicode", "Unicode"],
        ["helix", t("Helix")],
        ["levitate", t("Levitate")],
        ["spark", t("Spark")],
        ["orbit", "Orbit"],
        ["bars", t("Bars")],
        ["none", t("Still")],
      ], (v) => save({ character: v }), true)),
      srow(t("Show status words"), sw(p.show_working_text !== false, (v) => save({ show_working_text: v }))),
      srow(t("Show elapsed timer"), sw(Boolean(p.show_working_timer), (v) => save({ show_working_timer: v }))),
      srow(t("Tooltip shows"), select(p.tray_text, [["today_cost", t("Today's cost")], ["week_cost", t("This week's cost")], ["today_tokens", t("Today's tokens")], ["none", t("Nothing")]], (v) => save({ tray_text: v }))),
    ], t("The character walks while a tool is working and hops when a turn finishes.")),
    card("refresh", t("Prices"), [
      srow(t("Refresh prices online"), sw(p.refresh_prices, (v) => save({ refresh_prices: v })), t("models.dev, once a day")),
    ], t("Costs are worked out from list prices for API use. With this off, the copy shipped with the app is used.")),
    updatesCard(),
    h("div", { class: "about reveal" }, `UsageAI Bar ${S.version} · ${t("Logs are only read, never changed.")}`),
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
  const rows = [["claude", "Claude Code"], ["codex", "Codex"], ["gemini", "Gemini CLI"], ["antigravity", "Antigravity"]].map(([id, name]) => {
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
window.__USAGEAI_APPLY__ = (st) => apply(st, false);
apply(await call("State"));
opened();
