import { ArrowUpRight, Download, Terminal } from "lucide-react"
import type { SiteCopy } from "@/data/i18n"
import { assetUrl, RELEASE, type PlatformId } from "@/data/release"

interface Props {
  copy: SiteCopy["download"]
  visitorOS: PlatformId
}

export function DownloadSection({ copy, visitorOS }: Props) {
  return (
    <section id="download" className="editorial-section" aria-labelledby="download-title">
      <div className="wrap">
        <header className="section-head">
          <div>
            <p className="eyebrow">{copy.eyebrow}</p>
            <h2 id="download-title" className="section-title">
              {copy.headingBefore}
              <em>{copy.headingAccent}</em>
              {copy.headingAfter}
            </h2>
          </div>
          <p className="section-sub">{copy.sub}</p>
        </header>

        <ul className="m-0 grid list-none grid-cols-1 gap-5 p-0 lg:grid-cols-3">
          {copy.platforms.map((p) => {
            const yours = p.id === visitorOS
            return (
              <li
                key={p.id}
                data-platform={p.id}
                data-yours={yours ? "true" : undefined}
                className="flex flex-col gap-3.5 rounded-[22px] bg-[#f5f4f1] p-7 transition-shadow"
                style={{
                  boxShadow: yours
                    ? "inset 0 0 0 1.5px #151514, 0 24px 60px -36px rgb(0 0 0 / 0.38)"
                    : "inset 0 0 0 1px rgb(21 21 20 / 0.12)",
                }}
              >
                <div className="flex items-center justify-between gap-3">
                  <h3 lang="en" className="m-0 text-[2rem] font-medium tracking-[-0.04em] text-[#151514]">
                    {p.name}
                  </h3>
                  {yours && (
                    <span className="rounded-full bg-[#151514] px-2.5 py-1 text-[11px] font-medium text-[#ebe9e5]">
                      {copy.yoursBadge}
                    </span>
                  )}
                </div>
                <p className="m-0 min-h-[2.8em] text-sm leading-relaxed text-[#4b4a47]">{p.req}</p>
                <div className="mt-1 flex flex-wrap gap-2">
                  {p.files.map((f) => (
                    <a
                      key={f.file}
                      href={assetUrl(f.file)}
                      className={f.primary && yours ? "primary-btn" : "outline-btn !h-[42px] !px-4"}
                    >
                      {f.primary && <Download size={16} />}
                      <span>{f.label}</span>
                    </a>
                  ))}
                </div>
                <p className="m-0 mt-auto border-t border-black/[0.11] pt-3.5 text-xs leading-relaxed text-[#74726d]">
                  {p.tip}
                </p>
              </li>
            )
          })}
        </ul>

        {/* CLI strip */}
        <div className="mt-6 flex flex-col justify-between gap-4 rounded-[20px] bg-[#151514] p-6 text-[#f1efea] md:flex-row md:items-center">
          <div className="flex items-start gap-3.5">
            <span className="mt-0.5 inline-flex h-9 w-9 shrink-0 items-center justify-center rounded-full bg-white/10 text-[#ff9e4d]">
              <Terminal size={17} />
            </span>
            <div>
              <h3 className="m-0 text-base font-semibold tracking-[-0.02em]">{copy.cliTitle}</h3>
              <p className="m-0 mt-1 text-sm text-[#c3c0b9]">{copy.cliSub}</p>
            </div>
          </div>
          <code className="shrink-0 rounded-xl bg-white/[0.08] px-4 py-2.5 font-mono text-[13px] text-[#ffb070]">
            burnrate-core summary --days 7
          </code>
        </div>

        <div className="mt-6 flex flex-wrap items-center gap-x-6 gap-y-2 text-sm text-[#74726d]">
          <span>
            {copy.versionLabel} {RELEASE.version} · {RELEASE.date}
          </span>
          <span>{copy.updatesNote}</span>
          <a
            href={RELEASE.releasesUrl}
            target="_blank"
            rel="noreferrer"
            className="inline-flex items-center gap-1 font-medium text-[#151514] underline decoration-black/25 underline-offset-4 hover:decoration-black md:ml-auto"
          >
            {copy.allReleases}
            <ArrowUpRight size={14} />
          </a>
        </div>
      </div>
    </section>
  )
}
