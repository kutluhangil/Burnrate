import { useMemo } from "react"
import { Github } from "lucide-react"
import SplitGapHero from "@/components/ui/split-gap-hero"
import { InteractiveTour } from "@/components/InteractiveTour"
import { FeaturesSection } from "@/components/FeaturesSection"
import { RulesSection } from "@/components/RulesSection"
import { DownloadSection } from "@/components/DownloadSection"
import { FaqSection } from "@/components/FaqSection"
import { Footer } from "@/components/Footer"
import { COPY, type Lang } from "@/data/i18n"
import { detectOS, RELEASE } from "@/data/release"

export function App({ lang }: { lang: Lang }) {
  const copy = COPY[lang]
  const visitorOS = useMemo(() => detectOS(), [])

  const navRight = (
    <>
      <a
        href={RELEASE.repoUrl}
        target="_blank"
        rel="noreferrer"
        className="pill-nav-btn"
        aria-label="GitHub"
      >
        <Github size={14} />
        <span className="max-sm:hidden">GitHub</span>
      </a>
      <a href={copy.altLangHref} className="pill-nav-btn" lang={lang === "tr" ? "en" : "tr"}>
        {copy.altLangLabel}
      </a>
    </>
  )

  return (
    <div className="min-h-screen bg-[#ebe9e5] text-[#151514]">
      <SplitGapHero
        brand="UsageAI Bar"
        brandIcon="/favicon.png"
        links={copy.nav}
        navRight={navRight}
        eyebrow={copy.hero.eyebrow}
        left={copy.hero.left}
        right={copy.hero.right}
        body={copy.hero.body}
        ctaLabel={copy.hero.ctaByOS[visitorOS]}
        ctaHref="#download"
        secondaryCta={{ label: copy.hero.secondaryCta, href: "#tour" }}
        meta={copy.hero.meta}
        product={lang === "tr" ? "/hero-panel-tr.webp" : "/hero-panel-en.webp"}
        productAlt={copy.hero.productAlt}
        sky={["#3f8ec4", "#84c0e2", "#e2ecef"]}
        field="#ebe9e5"
        ink="#151514"
        height="100svh"
      />

      <main>
        <InteractiveTour copy={copy.tour} lang={lang} initialOS={visitorOS} />
        <FeaturesSection copy={copy.features} />
        <RulesSection copy={copy.rules} />
        <DownloadSection copy={copy.download} visitorOS={visitorOS} />
        <FaqSection copy={copy.faq} />
      </main>

      <Footer copy={copy.footer} />
    </div>
  )
}
