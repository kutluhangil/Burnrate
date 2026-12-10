#!/usr/bin/env node
/**
 * Syncs Burnrate's real HTML/CSS/JS frontend (windows/frontend) into site/public/tour
 * so the website's interactive tour never drifts from the real desktop app UI.
 *
 * Skips gracefully when ../windows/frontend is absent (e.g. inside the isolated site Docker build).
 * Pass --check to fail if any file is out of sync.
 */
import fs from "node:fs"
import path from "node:path"
import { fileURLToPath } from "node:url"

const here = path.dirname(fileURLToPath(import.meta.url))
const siteDir = path.resolve(here, "..")
const srcDir = path.resolve(siteDir, "..", "windows", "frontend")
const dstDir = path.join(siteDir, "public", "tour")
const checkOnly = process.argv.includes("--check")

if (!fs.existsSync(srcDir)) {
  console.log("sync-tour: ../windows/frontend not present, skipping.")
  process.exit(0)
}

const HOOK_ANCHOR = 'apply(await call("State"));'
const HOOK_LINE = "window.__BURNRATE_APPLY__ = (st) => apply(st, false);"

function transformAppJs(raw) {
  if (raw.includes(HOOK_LINE)) return raw
  if (!raw.includes(HOOK_ANCHOR)) {
    throw new Error(`sync-tour: expected anchor ${JSON.stringify(HOOK_ANCHOR)} in windows/frontend/app.js`)
  }
  return raw.replace(HOOK_ANCHOR, `${HOOK_LINE}\n${HOOK_ANCHOR}`)
}

const files = [
  { src: "style.css", dst: "app.css", transform: (s) => s },
  { src: "tr.json", dst: "tr.json", transform: (s) => s },
  { src: "app.js", dst: "app.js", transform: transformAppJs },
]

// Binary assets the frontend and the tray character use, copied byte for byte.
const assets = [
  { src: path.join(srcDir, "logos"), dst: path.join(dstDir, "logos") },
  { src: path.resolve(srcDir, "..", "sprites"), dst: path.join(dstDir, "sprites"), only: /^claude(-sleep)?\.png$/ },
]

let drifted = []
for (const { src, dst, only } of assets) {
  for (const name of fs.readdirSync(src).filter((n) => (only ? only.test(n) : n.endsWith(".png")))) {
    const from = fs.readFileSync(path.join(src, name))
    const to = path.join(dst, name)
    if (fs.existsSync(to) && fs.readFileSync(to).equals(from)) continue
    if (checkOnly) {
      drifted.push(path.relative(dstDir, to))
    } else {
      fs.mkdirSync(dst, { recursive: true })
      fs.writeFileSync(to, from)
      console.log(`sync-tour: updated public/tour/${path.relative(dstDir, to)}`)
    }
  }
}
for (const { src, dst, transform } of files) {
  const expected = transform(fs.readFileSync(path.join(srcDir, src), "utf8"))
  const dstPath = path.join(dstDir, dst)
  const current = fs.existsSync(dstPath) ? fs.readFileSync(dstPath, "utf8") : null
  if (current !== expected) {
    if (checkOnly) {
      drifted.push(dst)
    } else {
      fs.writeFileSync(dstPath, expected, "utf8")
      console.log(`sync-tour: updated public/tour/${dst}`)
    }
  }
}

if (checkOnly && drifted.length > 0) {
  console.error(`sync-tour: out of sync: ${drifted.join(", ")}. Run "npm run sync:tour".`)
  process.exit(1)
}
