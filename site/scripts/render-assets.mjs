// Renders offscreen transparent hero cutouts (TR & EN), OG cover, and README 2x screenshots
// using headless Playwright Chromium — zero desktop GUI automation.
import { execFileSync } from "node:child_process"
import fs from "node:fs"
import http from "node:http"
import path from "node:path"
import { fileURLToPath } from "node:url"
import { chromium } from "@playwright/test"

const __dirname = path.dirname(fileURLToPath(import.meta.url))
const siteDir = path.resolve(__dirname, "..")
const repoDir = path.resolve(siteDir, "..")
const tourDir = path.join(siteDir, "public", "tour")

const MIME = {
  ".html": "text/html; charset=utf-8",
  ".css": "text/css; charset=utf-8",
  ".js": "application/javascript; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".png": "image/png",
  ".webp": "image/webp",
  ".svg": "image/svg+xml",
}

function startStatic(rootDir) {
  return new Promise((resolve) => {
    const server = http.createServer((req, res) => {
      const urlPath = (req.url || "/").split("?")[0]
      let file = path.join(rootDir, urlPath === "/" ? "index.html" : urlPath)
      if (fs.existsSync(file) && fs.statSync(file).isDirectory()) {
        file = path.join(file, "index.html")
      }
      if (!fs.existsSync(file)) {
        res.writeHead(404)
        res.end("not found")
        return
      }
      const ext = path.extname(file)
      res.writeHead(200, { "Content-Type": MIME[ext] || "application/octet-stream" })
      fs.createReadStream(file).pipe(res)
    })
    server.listen(0, "127.0.0.1", () => {
      const addr = server.address()
      resolve({ server, port: addr.port })
    })
  })
}

async function renderHeroCutout(browser, baseUrl, lang, outPng, outWebp) {
  const ctx = await browser.newContext({ viewport: { width: 558, height: 880 }, deviceScaleFactor: 2 })
  const page = await ctx.newPage()
  await page.goto(`${baseUrl}/tour/index.html?lang=${lang}&os=macos`, { waitUntil: "networkidle" })
  await page.waitForTimeout(700)

  // Isolate just a crisp macOS menu bar pill + Token Totem badge + ember panel on a transparent background
  await page.evaluate((lng) => {
    document.documentElement.style.background = "transparent"
    document.body.style.background = "transparent"
    const desktop = document.getElementById("desktop")
    desktop.style.background = "transparent"
    desktop.querySelectorAll(".wallpaper, .os-bar").forEach((el) => (el.style.display = "none"))

    // Add floating menu bar status pill right above the panel
    const pill = document.createElement("div")
    pill.style.cssText =
      "position:absolute;top:24px;left:50%;transform:translateX(-50%);display:flex;align-items:center;gap:10px;height:40px;padding:0 16px;border-radius:999px;background:rgba(20,14,11,0.92);border:1px solid rgba(255,255,255,0.16);box-shadow:0 12px 30px rgba(0,0,0,0.35);color:#f5f2ef;font:600 13.5px/1 system-ui,-apple-system,sans-serif;z-index:20;"
    pill.innerHTML =
      `<img src="../favicon.png" width="22" height="22" style="border-radius:5px" />` +
      `<span>Burnrate</span>` +
      `<span style="width:6px;height:6px;border-radius:50%;background:#5fbf7a;box-shadow:0 0 8px #5fbf7a"></span>` +
      `<span style="color:#ff9e4d;font-variant-numeric:tabular-nums">~$6.79</span>`
    desktop.appendChild(pill)

    // Center and frame the panel cleanly inside 558x880
    const shell = document.getElementById("app-shell")
    shell.style.cssText =
      "position:absolute;top:82px;left:50%;transform:translateX(-50%);width:420px;height:748px;border-radius:26px;overflow:hidden;border:1px solid rgba(255,255,255,0.22);box-shadow:0 28px 60px rgba(0,0,0,0.45);z-index:10;"
    const root = document.getElementById("root")
    root.style.height = "100%"
    const panel = document.getElementById("panel")
    panel.style.padding = "18px 18px 16px"
    panel.style.overflow = "hidden"

    // Show rich Week view with projects & live session — fits completely without clipping
    const st = window.__BURNRATE_MOCK__.State()
    st.prefs.language = lng
    st.prefs.show_quotas = false
    st.prefs.show_projects = true
    st.prefs.show_coverage = true
    window.__BURNRATE_MOCK__.SavePrefs(st.prefs)
    window.__BURNRATE_APPLY__(window.__BURNRATE_MOCK__.State())
  }, lang)

  await page.waitForTimeout(950)
  await page.screenshot({ path: outPng, omitBackground: true })
  await ctx.close()

  if (outWebp) {
    try {
      execFileSync("cwebp", ["-quiet", "-q", "90", "-alpha_q", "100", outPng, "-o", outWebp])
    } catch {
      fs.copyFileSync(outPng, outWebp)
    }
  }
}

async function renderReadmeShots(browser, baseUrl) {
  const mediaDir = path.join(repoDir, "docs", "media")

  // 1. Default panel (EN)
  {
    const ctx = await browser.newContext({ viewport: { width: 382, height: 615 }, deviceScaleFactor: 2 })
    const page = await ctx.newPage()
    await page.goto(`${baseUrl}/tour/index.html?lang=en&os=macos`, { waitUntil: "networkidle" })
    await page.waitForTimeout(500)
    await page.evaluate(() => {
      document.querySelectorAll(".wallpaper, .os-bar").forEach((el) => (el.style.display = "none"))
      const shell = document.getElementById("app-shell")
      shell.style.cssText = "position:fixed;inset:0;left:0;top:0;transform:none;width:100%;height:100%;border-radius:0;box-shadow:none;"
      const st = window.__BURNRATE_MOCK__.State()
      st.prefs.show_provider_details = false
      st.prefs.show_projects = false
      st.prefs.show_quotas = false
      st.prefs.show_coverage = false
      window.__BURNRATE_MOCK__.SavePrefs(st.prefs)
      window.__BURNRATE_APPLY__(window.__BURNRATE_MOCK__.State())
    })
    await page.waitForTimeout(900)
    await page.screenshot({ path: path.join(mediaDir, "panel.png") })
    await ctx.close()
  }

  // 2. Settings General tab scrolled to show Updates / Check for updates
  {
    const ctx = await browser.newContext({ viewport: { width: 382, height: 615 }, deviceScaleFactor: 2 })
    const page = await ctx.newPage()
    await page.goto(`${baseUrl}/tour/index.html?lang=en&os=macos`, { waitUntil: "networkidle" })
    await page.waitForTimeout(500)
    await page.evaluate(() => {
      document.querySelectorAll(".wallpaper, .os-bar").forEach((el) => (el.style.display = "none"))
      const shell = document.getElementById("app-shell")
      shell.style.cssText = "position:fixed;inset:0;left:0;top:0;transform:none;width:100%;height:100%;border-radius:0;box-shadow:none;"
      document.querySelector('#panel .footer button[title="Settings"]')?.click()
    })
    await page.waitForTimeout(450)
    await page.evaluate(() => {
      const s = document.getElementById("settings")
      if (s) s.scrollTop = s.scrollHeight
    })
    await page.waitForTimeout(300)
    await page.screenshot({ path: path.join(mediaDir, "settings.png") })
    await ctx.close()
  }

  // 3. Every extra on (EN)
  {
    const ctx = await browser.newContext({ viewport: { width: 382, height: 780 }, deviceScaleFactor: 2 })
    const page = await ctx.newPage()
    await page.goto(`${baseUrl}/tour/index.html?lang=en&os=macos`, { waitUntil: "networkidle" })
    await page.waitForTimeout(500)
    await page.evaluate(() => {
      document.querySelectorAll(".wallpaper, .os-bar").forEach((el) => (el.style.display = "none"))
      const shell = document.getElementById("app-shell")
      shell.style.cssText = "position:fixed;inset:0;left:0;top:0;transform:none;width:100%;height:100%;border-radius:0;box-shadow:none;"
      const st = window.__BURNRATE_MOCK__.State()
      st.prefs.show_provider_details = true
      st.prefs.show_projects = true
      st.prefs.show_quotas = true
      st.prefs.show_last30 = true
      st.prefs.show_coverage = true
      window.__BURNRATE_MOCK__.SavePrefs(st.prefs)
      window.__BURNRATE_APPLY__(window.__BURNRATE_MOCK__.State())
    })
    await page.waitForTimeout(300)
    await page.evaluate(() => {
      document.querySelector("#panel .row.clickable")?.click()
    })
    await page.waitForTimeout(900)
    await page.screenshot({ path: path.join(mediaDir, "panel-extras.png") })
    await ctx.close()
  }
}

async function renderOG(browser, baseUrl) {
  const iconB64 = fs.readFileSync(path.join(repoDir, "docs", "design", "icon.png")).toString("base64")
  const ctx = await browser.newContext({ viewport: { width: 1200, height: 630 }, deviceScaleFactor: 1 })
  const page = await ctx.newPage()
  await page.setContent(`
    <!doctype html>
    <html>
    <body style="margin:0;width:1200px;height:630px;display:flex;align-items:center;justify-content:space-between;padding:0 88px;box-sizing:border-box;background:linear-gradient(155deg,#ebe9e5 0%,#e2ded7 100%);font-family:system-ui,-apple-system,sans-serif;color:#151514;">
      <div style="max-width:600px;">
        <div style="display:flex;align-items:center;gap:14px;margin-bottom:28px;">
          <img src="data:image/png;base64,${iconB64}" width="68" height="68" />
          <span style="font-size:24px;font-weight:600;letter-spacing:-0.02em;">Burnrate</span>
        </div>
        <h1 style="margin:0;font-size:66px;line-height:0.98;letter-spacing:-0.04em;font-weight:600;">
          Every token.<br/><span style="font-family:Georgia,serif;font-style:italic;font-weight:400;color:#b85a39;">Priced live.</span>
        </h1>
        <p style="margin:24px 0 0;font-size:21px;line-height:1.45;color:#4b4a47;">
          Local menu bar meter for Claude Code, Codex, Antigravity &amp; Gemini CLI. macOS · Linux · Windows.
        </p>
      </div>
      <img src="${baseUrl}/hero-panel-en.png" style="height:560px;filter:drop-shadow(0 24px 40px rgba(0,0,0,0.22));" />
    </body>
    </html>
  `, { waitUntil: "networkidle" })
  await page.waitForTimeout(200)
  await page.screenshot({ path: path.join(siteDir, "public", "og-cover.png") })
  await ctx.close()
}

const { server, port } = await startStatic(path.join(siteDir, "public"))
const baseUrl = `http://127.0.0.1:${port}`
const browser = await chromium.launch({ headless: true })

try {
  const trPng = path.join(siteDir, "public", "hero-panel-tr.png")
  const enPng = path.join(siteDir, "public", "hero-panel-en.png")
  await renderHeroCutout(browser, baseUrl, "tr", trPng, path.join(siteDir, "public", "hero-panel-tr.webp"))
  await renderHeroCutout(browser, baseUrl, "en", enPng, path.join(siteDir, "public", "hero-panel-en.webp"))
  await renderOG(browser, baseUrl)
  fs.rmSync(trPng, { force: true })
  fs.rmSync(enPng, { force: true })
  await renderReadmeShots(browser, baseUrl)
  console.log("assets rendered successfully")
} finally {
  await browser.close()
  server.close()
}
