#!/usr/bin/env node
/**
 * Syncs UsageAI Bar's real HTML/CSS/JS frontend (windows/frontend) into site/public/tour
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
const HOOK_LINE = "window.__USAGEAI_APPLY__ = (st) => apply(st, false);"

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

let drifted = []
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
