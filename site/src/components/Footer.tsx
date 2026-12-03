import { ArrowUpRight } from "lucide-react"
import type { SiteCopy } from "@/data/i18n"
import { RELEASE } from "@/data/release"

export function Footer({ copy }: { copy: SiteCopy["footer"] }) {
  return (
    <footer className="border-t border-black/[0.11] py-12">
      <div className="wrap flex flex-col gap-6 md:flex-row md:items-end md:justify-between">
        <div className="flex flex-col gap-2">
          <div className="flex items-center gap-2.5">
            <img src="/favicon.png" alt="" width={24} height={24} className="rounded-md" />
            <span lang="en" className="text-[15px] font-semibold tracking-[-0.02em] text-[#151514]">
              UsageAI Bar
            </span>
            <span className="text-xs text-[#74726d]">v{RELEASE.version}</span>
          </div>
          <p className="m-0 max-w-md text-xs leading-relaxed text-[#74726d]">{copy.tagline}</p>
        </div>

        <div className="flex flex-col items-start gap-2 md:items-end">
          <div className="flex flex-wrap items-center gap-5 text-sm font-medium text-[#151514]">
            <a
              href={RELEASE.repoUrl}
              target="_blank"
              rel="noreferrer"
              className="inline-flex items-center gap-1 no-underline hover:underline"
            >
              {copy.github}
              <ArrowUpRight size={13} />
            </a>
            <a
              href={RELEASE.releasesUrl}
              target="_blank"
              rel="noreferrer"
              className="inline-flex items-center gap-1 no-underline hover:underline"
            >
              {copy.releases}
              <ArrowUpRight size={13} />
            </a>
            <span className="text-[#74726d]">{copy.license}</span>
          </div>
          <p className="m-0 text-[11.5px] text-[#74726d]">{copy.credit}</p>
        </div>
      </div>
    </footer>
  )
}
