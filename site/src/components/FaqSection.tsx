import { useState } from "react"
import { Plus } from "lucide-react"
import type { SiteCopy } from "@/data/i18n"

export function FaqSection({ copy }: { copy: SiteCopy["faq"] }) {
  const [open, setOpen] = useState<number | null>(0)

  return (
    <section id="faq" className="editorial-section" aria-labelledby="faq-title">
      <div className="wrap">
        <header className="section-head">
          <div>
            <p className="eyebrow">{copy.eyebrow}</p>
            <h2 id="faq-title" className="section-title">
              {copy.headingBefore}
              <em>{copy.headingAccent}</em>
              {copy.headingAfter}
            </h2>
          </div>
          <p className="section-sub">{copy.sub}</p>
        </header>

        <div className="mx-auto max-w-[860px] divide-y divide-black/[0.11] border-y border-black/[0.11]">
          {copy.items.map((item, idx) => {
            const isOpen = open === idx
            return (
              <div key={item.q}>
                <button
                  type="button"
                  aria-expanded={isOpen}
                  onClick={() => setOpen(isOpen ? null : idx)}
                  className="flex w-full items-center justify-between gap-4 py-5 text-left text-[1.02rem] font-medium tracking-[-0.015em] text-[#151514] transition-opacity hover:opacity-75"
                >
                  <span>{item.q}</span>
                  <Plus
                    size={18}
                    className={`shrink-0 text-[#74726d] transition-transform duration-200 ${isOpen ? "rotate-45" : ""}`}
                  />
                </button>
                {isOpen && (
                  <p className="m-0 pb-5 pr-8 text-[0.94rem] leading-relaxed text-[#4b4a47]">{item.a}</p>
                )}
              </div>
            )
          })}
        </div>
      </div>
    </section>
  )
}
