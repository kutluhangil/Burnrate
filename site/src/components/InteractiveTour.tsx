import { useEffect, useRef, useState } from "react"
import { ChevronLeft, ChevronRight, Pause, Play } from "lucide-react"
import type { SiteCopy } from "@/data/i18n"
import type { PlatformId } from "@/data/release"

interface Props {
  copy: SiteCopy["tour"]
  lang: "tr" | "en"
  initialOS: PlatformId
}

const SYSTEMS: { id: PlatformId; label: string }[] = [
  { id: "macos", label: "macOS" },
  { id: "windows", label: "Windows" },
  { id: "linux", label: "Linux" },
]

export function InteractiveTour({ copy, lang, initialOS }: Props) {
  const frameRef = useRef<HTMLDivElement | null>(null)
  const iframeRef = useRef<HTMLIFrameElement | null>(null)
  const progressRef = useRef<HTMLElement | null>(null)

  const [os, setOs] = useState<PlatformId>(initialOS)
  const [chapterIndex, setChapterIndex] = useState(0)
  const [playing, setPlaying] = useState(true)
  const [ready, setReady] = useState(false)
  const [visible, setVisible] = useState(false)
  const [docHidden, setDocHidden] = useState(() => (typeof document !== "undefined" ? document.hidden : false))
  const [scale, setScale] = useState(1)

  const playingRef = useRef(playing)
  const visibleRef = useRef(false)
  const readyRef = useRef(ready)
  const chapterRef = useRef(chapterIndex)
  const elapsedRef = useRef(0)

  playingRef.current = playing
  readyRef.current = ready
  chapterRef.current = chapterIndex

  const send = (msg: Record<string, unknown>) => {
    if (!readyRef.current) return
    iframeRef.current?.contentWindow?.postMessage({ usageaiTour: 1, ...msg }, window.location.origin)
  }

  useEffect(() => {
    if (window.matchMedia("(prefers-reduced-motion: reduce)").matches) {
      setPlaying(false)
    }
    const frame = frameRef.current
    if (!frame) return
    const fit = () => {
      if (window.matchMedia("(max-width: 719px)").matches) {
        setScale(1)
      } else {
        setScale(Math.min(1, frame.clientWidth / 1200))
      }
    }
    fit()
    const ro = new ResizeObserver(fit)
    ro.observe(frame)

    const io = new IntersectionObserver(
      ([entry]) => {
        visibleRef.current = entry.isIntersecting
        setVisible(entry.isIntersecting)
      },
      { threshold: 0.3 },
    )
    io.observe(frame)
    const onVis = () => setDocHidden(document.hidden)
    document.addEventListener("visibilitychange", onVis)
    return () => {
      ro.disconnect()
      io.disconnect()
      document.removeEventListener("visibilitychange", onVis)
    }
  }, [])

  useEffect(() => {
    const onMessage = (e: MessageEvent) => {
      if (e.source !== iframeRef.current?.contentWindow || e.origin !== window.location.origin) return
      if (!e.data?.usageaiTour) return
      if (e.data.ready) {
        setReady(true)
        readyRef.current = true
        send({ os, lang, chapter: copy.chapters[chapterRef.current].id })
      }
      if (e.data.interact && playingRef.current) {
        setPlaying(false)
      }
    }
    window.addEventListener("message", onMessage)
    return () => window.removeEventListener("message", onMessage)
  }, [copy.chapters, lang, os])

  useEffect(() => {
    send({ os })
  }, [os])

  useEffect(() => {
    send({ chapter: copy.chapters[chapterIndex].id })
  }, [chapterIndex, copy.chapters])

  useEffect(() => {
    const bar = progressRef.current
    if (!playing) {
      if (bar) bar.style.transform = "scaleX(0)"
      return
    }
    if (!visible || !ready || docHidden) return

    let raf = 0
    let started = performance.now() - elapsedRef.current

    const tick = (now: number) => {
      if (!playingRef.current || !visibleRef.current || !readyRef.current || document.hidden) return
      const elapsed = now - started
      elapsedRef.current = elapsed
      const duration = copy.chapters[chapterRef.current].duration
      if (bar) bar.style.transform = `scaleX(${Math.min(1, elapsed / duration)})`
      if (elapsed >= duration) {
        elapsedRef.current = 0
        started = now
        setChapterIndex((prev) => (prev + 1) % copy.chapters.length)
      }
      raf = requestAnimationFrame(tick)
    }

    raf = requestAnimationFrame(tick)
    return () => cancelAnimationFrame(raf)
  }, [playing, visible, ready, docHidden, copy.chapters])

  const current = copy.chapters[chapterIndex]
  const frameRadius = os === "windows" ? 10 : os === "linux" ? 14 : 18

  const jump = (next: number) => {
    elapsedRef.current = 0
    if (progressRef.current) progressRef.current.style.transform = "scaleX(0)"
    setPlaying(false)
    setChapterIndex((next + copy.chapters.length) % copy.chapters.length)
  }

  return (
    <section id="tour" className="editorial-section editorial-section--first" aria-labelledby="tour-title">
      <div className="wrap">
        <header className="section-head">
          <div>
            <p className="eyebrow">{copy.eyebrow}</p>
            <h2 id="tour-title" className="section-title">
              {copy.headingBefore}
              <em>{copy.headingAccent}</em>
              {copy.headingAfter}
            </h2>
          </div>
          <p className="section-sub">{copy.sub}</p>
        </header>

        <div className="flex flex-col items-center gap-5">
          {/* 1200x750 interactive desktop stage (faithful Perde stage proportions) */}
          <div
            ref={frameRef}
            data-os={os}
            className="relative w-full max-w-[1200px] overflow-hidden bg-[#0b0a09] transition-[border-radius] duration-300 max-md:h-[640px] max-md:aspect-auto md:aspect-[1200/750]"
            style={{
              borderRadius: `${frameRadius * scale}px`,
              boxShadow:
                "0 0 0 0.5px rgb(0 0 0 / 0.22), 0 46px 105px -42px rgb(0 0 0 / 0.52), 0 0 130px -45px rgb(217 119 87 / 0.35)",
            }}
          >
            <iframe
              ref={iframeRef}
              title={`UsageAI Bar · ${current.name}`}
              src={`/tour/?lang=${lang}&os=${initialOS}`}
              className="absolute left-0 top-0 border-0 bg-transparent max-md:h-full max-md:w-full md:h-[750px] md:w-[1200px]"
              style={{
                transform: scale < 1 ? `scale(${scale})` : undefined,
                transformOrigin: "0 0",
              }}
            />
          </div>

          {/* Perde-style glass controls row: chapterbar + macOS / Windows / Linux switcher */}
          <div className="flex w-full flex-wrap items-center justify-center gap-3">
            <div className="glass-pill flex w-full max-w-[650px] items-center gap-1 p-1.5" style={{ borderRadius: "28px" }}>
              <button
                type="button"
                className="glass-btn !w-10 !px-0 shrink-0"
                aria-label={copy.prev}
                onClick={() => jump(chapterIndex - 1)}
              >
                <ChevronLeft size={18} />
              </button>

              <button
                type="button"
                className="glass-btn !w-10 !px-0 shrink-0"
                aria-label={playing ? copy.pause : copy.play}
                onClick={() => setPlaying((p) => !p)}
              >
                {playing ? <Pause size={16} /> : <Play size={16} />}
              </button>

              <div className="relative min-w-0 flex-1 px-3 py-1 pb-2.5" aria-live="polite">
                <p className="m-0 flex items-baseline gap-2.5 text-[15px] font-semibold leading-snug text-[#151514]">
                  <span className="truncate">{current.name}</span>{" "}
                  <span className="shrink-0 text-[13px] font-medium tabular-nums text-[#74726d]">
                    {chapterIndex + 1} {copy.of} {copy.chapters.length}
                  </span>
                </p>
                <p className="m-0 mt-0.5 line-clamp-2 text-[13.5px] leading-snug text-[#4b4a47]">{current.line}</p>
                <span
                  className="absolute bottom-0.5 left-3 right-3 h-[2px] overflow-hidden rounded-full bg-black/10"
                  aria-hidden
                >
                  <i
                    ref={progressRef}
                    className="block h-full w-full origin-left scale-x-0 bg-[#151514]"
                  />
                </span>
              </div>

              <button
                type="button"
                className="glass-btn !w-10 !px-0 shrink-0"
                aria-label={copy.next}
                onClick={() => jump(chapterIndex + 1)}
              >
                <ChevronRight size={18} />
              </button>
            </div>

            <div className="glass-pill flex items-center gap-0.5 p-1.5" role="radiogroup" aria-label={copy.osLabel}>
              {SYSTEMS.map((s) => {
                const active = os === s.id
                return (
                  <button
                    key={s.id}
                    type="button"
                    role="radio"
                    lang="en"
                    aria-checked={active}
                    className="glass-btn !px-4"
                    onClick={() => setOs(s.id)}
                  >
                    {s.label}
                  </button>
                )
              })}
            </div>
          </div>

          {/* Chapter dots / quick jump strip */}
          <ol className="m-0 flex list-none flex-wrap justify-center gap-1.5 p-0" aria-label={copy.eyebrow}>
            {copy.chapters.map((c, idx) => {
              const active = idx === chapterIndex
              return (
                <li key={c.id}>
                  <button
                    type="button"
                    aria-current={active ? "true" : undefined}
                    onClick={() => jump(idx)}
                    className={`rounded-full px-3 py-1.5 text-xs font-medium transition ${
                      active
                        ? "bg-[#151514] text-[#ebe9e5]"
                        : "bg-black/[0.045] text-[#4b4a47] hover:bg-black/[0.09] hover:text-[#151514]"
                    }`}
                  >
                    {idx + 1}. {c.name}
                  </button>
                </li>
              )
            })}
          </ol>
        </div>
      </div>
    </section>
  )
}
