import { Bot, Clock, Coins, Cpu, Gauge, LayoutGrid, Layers, RefreshCw } from "lucide-react"
import type { SiteCopy } from "@/data/i18n"

const ICON_MAP = {
  layers: Layers,
  coins: Coins,
  clock: Clock,
  gauge: Gauge,
  bot: Bot,
  refresh: RefreshCw,
  layout: LayoutGrid,
  cpu: Cpu,
}

export function FeaturesSection({ copy }: { copy: SiteCopy["features"] }) {
  return (
    <section id="features" className="editorial-section" aria-labelledby="features-title">
      <div className="wrap">
        <header className="section-head">
          <div>
            <p className="eyebrow">{copy.eyebrow}</p>
            <h2 id="features-title" className="section-title">
              {copy.headingBefore}
              <em>{copy.headingAccent}</em>
              {copy.headingAfter}
            </h2>
          </div>
          <p className="section-sub">{copy.sub}</p>
        </header>

        <div className="grid grid-cols-1 gap-4 md:grid-cols-2 lg:grid-cols-3">
          {copy.items.map((item) => {
            const Icon = ICON_MAP[item.icon]
            return (
              <article
                key={item.title}
                className="flex flex-col justify-between gap-5 rounded-[20px] bg-[#f5f4f1] p-6 ring-1 ring-inset ring-black/[0.10]"
              >
                <div className="flex items-center justify-between gap-3">
                  <span className="inline-flex h-9 w-9 items-center justify-center rounded-full bg-black/[0.05] text-[#151514]">
                    <Icon size={17} strokeWidth={1.75} />
                  </span>
                  <span className="rounded-full bg-black/[0.05] px-2.5 py-1 text-[11px] font-medium tracking-wide text-[#4b4a47]">
                    {item.tag}
                  </span>
                </div>
                <div>
                  <h3 className="m-0 text-[1.15rem] font-semibold tracking-[-0.025em] text-[#151514]">
                    {item.title}
                  </h3>
                  <p className="m-0 mt-2 text-[0.92rem] leading-relaxed text-[#4b4a47]">{item.body}</p>
                </div>
              </article>
            )
          })}
        </div>
      </div>
    </section>
  )
}
