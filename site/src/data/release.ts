export const RELEASE = {
  version: "0.5.0",
  tag: "v0.5.0",
  date: "2026-12-08",
  // Asset names: Burnrate-<v>.dmg, Burnrate-<v>-windows-<arch>-setup.exe, burnrate_<v>_<arch>.deb.
  fileName: "Burnrate",
  packageName: "burnrate",
  repo: "kutluhangil/Burnrate",
  repoUrl: "https://github.com/kutluhangil/Burnrate",
  releasesUrl: "https://github.com/kutluhangil/Burnrate/releases/latest",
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
