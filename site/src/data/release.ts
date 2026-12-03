export const RELEASE = {
  version: "0.3.0",
  tag: "v0.3.0",
  date: "2026-12-03",
  repo: "kutluhangil/UsageAI-Bar",
  repoUrl: "https://github.com/kutluhangil/UsageAI-Bar",
  releasesUrl: "https://github.com/kutluhangil/UsageAI-Bar/releases/latest",
} as const

export function assetUrl(filename: string): string {
  return `https://github.com/${RELEASE.repo}/releases/download/${RELEASE.tag}/${filename}`
}

export type PlatformId = "macos" | "windows" | "linux"

export function detectOS(): PlatformId {
  if (typeof navigator === "undefined") return "macos"
  const ua = (navigator.userAgent + " " + (navigator.platform || "")).toLowerCase()
  if (ua.includes("win")) return "windows"
  if (ua.includes("linux") && !ua.includes("android")) return "linux"
  return "macos"
}
