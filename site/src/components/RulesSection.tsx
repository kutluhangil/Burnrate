import { Check } from "lucide-react"
import type { SiteCopy } from "@/data/i18n"

export function RulesSection({ copy }: { copy: SiteCopy["rules"] }) {
  return (
    <section id="rules" className="editorial-section" aria-labelledby="rules-title">
      <div className="wrap">
        <header className="section-head">
          <div>
            <p className="eyebrow">{copy.eyebrow}</p>
            <h2 id="rules-title" className="section-title">
              {copy.headingBefore}
              <em>{copy.headingAccent}</em>
              {copy.headingAfter}
            </h2>
          </div>
          <p className="section-sub">{copy.sub}</p>
        </header>

        <div className="overflow-hidden rounded-[22px] bg-[#f5f4f1] ring-1 ring-inset ring-black/[0.11]">
          <div className="hidden grid-cols-[1.1fr_1fr] border-b border-black/[0.10] px-6 py-3.5 text-xs font-semibold uppercase tracking-wider text-[#74726d] md:grid">
            <span>{copy.colRule}</span>
            <span>{copy.colWhy}</span>
          </div>
          <ul className="m-0 list-none divide-y divide-black/[0.09] p-0">
            {copy.rows.map((row) => (
              <li
                key={row.rule}
                className="grid grid-cols-1 gap-2 px-6 py-5 md:grid-cols-[1.1fr_1fr] md:items-center md:gap-8"
              >
                <div className="flex items-start gap-3">
                  <span className="mt-0.5 inline-flex h-5 w-5 shrink-0 items-center justify-center rounded-full bg-[#3f8a4f]/15 text-[#3f8a4f]">
                    <Check size={12} strokeWidth={2.5} />
                  </span>
                  <span className="text-[0.95rem] font-medium leading-snug text-[#151514]">{row.rule}</span>
                </div>
                <p className="m-0 pl-8 text-[0.9rem] leading-relaxed text-[#4b4a47] md:pl-0">{row.why}</p>
              </li>
            ))}
          </ul>
        </div>
      </div>
    </section>
  )
}
