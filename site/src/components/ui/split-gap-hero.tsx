"use client"

import { useEffect, useRef, type CSSProperties, type ReactNode } from "react"
import { ArrowRight } from "lucide-react"

/**
 * Split Gap Hero
 * A centred hero whose headline breaks in two around a product cut-out. The product stands
 * on a curved horizon between a drifting sky and a pale field, so it reads as part of the
 * sentence. Build-in: sky, product drop, left half, right half, copy, CTA. The pointer tilts
 * the product and leans the two halves; a glint sweeps the product every few seconds.
 */

export type SplitGapHeroProps = {
  brand?: string
  brandIcon?: string
  links?: { label: string; href: string }[]
  navRight?: ReactNode
  eyebrow?: string
  left?: string
  right?: string
  body?: string
  ctaLabel?: string
  ctaHref?: string
  secondaryCta?: { label: string; href: string }
  meta?: string
  /** Transparent PNG/WebP cut-out of the product, tall rather than wide works best. */
  product?: string
  productAlt?: string
  /** Sky colours, top to horizon. */
  sky?: [string, string, string]
  field?: string
  ink?: string
  height?: string | number
  className?: string
}

const CSS =
  ".sgh-root{position:relative;width:100%;overflow:hidden;container-type:size;background:var(--sgh-field);color:var(--sgh-ink);font-family:'Geist Variable',Inter,ui-sans-serif,system-ui,sans-serif;isolation:isolate}" +
  ".sgh-root *{box-sizing:border-box}" +
  ".sgh-root img{max-width:none;display:block}" +
  ".sgh-sky{position:absolute;inset:0 0 auto 0;height:100cqh;background:linear-gradient(180deg,var(--sgh-s1) 0%,var(--sgh-s2) 34%,var(--sgh-s3) 58%,var(--sgh-s3) 100%);overflow:hidden}" +
  ".sgh-cloud{position:absolute;border-radius:50%;background:radial-gradient(closest-side,rgba(255,255,255,.72),rgba(255,255,255,0));filter:blur(6px);animation:sgh-drift linear infinite}" +
  ".sgh-field{position:absolute;left:50%;width:max(160cqw,240cqh);margin-left:calc(max(160cqw,240cqh) / -2);top:calc(50cqh - var(--sgh-ph) * .12);height:220cqh;border-radius:50%;background:var(--sgh-field);box-shadow:0 -1px 0 rgba(255,255,255,.65),0 -30px 60px -30px rgba(255,255,255,.55)}" +
  ".sgh-nav{position:absolute;top:0;left:0;right:0;display:flex;align-items:center;justify-content:space-between;gap:16px;padding:clamp(14px,2.4cqh,26px) clamp(18px,5cqw,72px);font-size:13px;z-index:5}" +
  ".sgh-brand{display:inline-flex;align-items:center;gap:9px;font-family:'Inter Tight','Geist Variable',Inter,sans-serif;font-weight:600;font-size:15px;letter-spacing:-.015em;color:var(--sgh-ink);text-decoration:none}" +
  ".sgh-brand img{width:24px;height:24px;border-radius:6px;box-shadow:0 2px 6px rgba(0,0,0,.18)}" +
  ".sgh-links{display:flex;align-items:center;gap:clamp(14px,2.4cqw,28px)}" +
  ".sgh-links a{color:var(--sgh-ink);opacity:.78;text-decoration:none;font-weight:500;transition:opacity .2s}" +
  ".sgh-links a:hover{opacity:1}" +
  ".sgh-nav-right{display:flex;align-items:center;gap:8px}" +
  ".sgh-eyebrow{position:absolute;left:0;right:0;text-align:center;top:calc(50cqh - var(--sgh-ph) * .5 - 7cqh);font-size:clamp(11px,1.45cqh,13.5px);font-weight:500;letter-spacing:.04em;color:color-mix(in oklab,var(--sgh-ink) 78%,transparent);z-index:3}" +
  ".sgh-row{position:absolute;left:0;right:0;top:50cqh;height:0;display:flex;align-items:center;justify-content:center;gap:var(--sgh-gap);z-index:3;perspective:900px}" +
  ".sgh-half{font-family:'Inter Tight','Geist Variable',Inter,sans-serif;font-weight:500;font-size:var(--sgh-fs);line-height:1;letter-spacing:-.038em;white-space:nowrap;margin:0}" +
  ".sgh-half span{display:inline-block;transition:transform .9s cubic-bezier(.2,.7,.2,1)}" +
  ".sgh-l span{transform-origin:100% 50%;transform:rotateY(calc(16deg + var(--sgh-px) * 6deg)) rotateZ(-1.6deg)}" +
  ".sgh-r span{transform-origin:0% 50%;transform:rotateY(calc(-16deg + var(--sgh-px) * 6deg)) rotateZ(1.6deg)}" +
  ".sgh-prod{position:relative;flex:none;height:var(--sgh-ph);width:calc(var(--sgh-ph) * var(--sgh-ar));transform:translateY(calc(var(--sgh-ph) * -.06))}" +
  ".sgh-float{position:absolute;inset:0;animation:sgh-bob 6s ease-in-out infinite}" +
  ".sgh-tilt{position:absolute;inset:0;transform:perspective(900px) rotateY(calc(var(--sgh-px) * 10deg)) rotateX(calc(var(--sgh-py) * -7deg))}" +
  ".sgh-prod img{width:100%;height:100%;object-fit:contain;filter:drop-shadow(0 22px 28px rgba(20,24,32,.24))}" +
  ".sgh-glint{position:absolute;inset:0;-webkit-mask-size:contain;mask-size:contain;-webkit-mask-repeat:no-repeat;mask-repeat:no-repeat;-webkit-mask-position:center;mask-position:center;background:linear-gradient(105deg,transparent 35%,rgba(255,255,255,.45) 48%,transparent 60%);background-size:300% 100%;background-position:120% 0;animation:sgh-glint 7s 3.4s ease-in-out infinite;mix-blend-mode:screen;pointer-events:none}" +
  ".sgh-shadow{position:absolute;left:12%;right:12%;bottom:calc(var(--sgh-ph) * -.035);height:calc(var(--sgh-ph) * .09);border-radius:50%;background:radial-gradient(closest-side,rgba(28,36,44,.42),rgba(28,36,44,.16) 55%,rgba(28,36,44,0));animation:sgh-shade 6s ease-in-out infinite;z-index:-1}" +
  ".sgh-copy{position:absolute;left:50%;top:calc(50cqh + var(--sgh-ph) * .54 + 3.4cqh);width:min(520px,88cqw);transform:translateX(-50%);text-align:center;z-index:3;display:flex;flex-direction:column;align-items:center;gap:clamp(12px,2.1cqh,20px)}" +
  ".sgh-copy p{margin:0;font-size:clamp(13px,1.8cqh,15.5px);line-height:1.55;color:var(--sgh-muted)}" +
  ".sgh-actions{display:flex;flex-wrap:wrap;align-items:center;justify-content:center;gap:12px 18px}" +
  ".sgh-cta{display:inline-flex;align-items:center;gap:9px;height:44px;padding:0 22px;border-radius:999px;background:var(--sgh-ink);color:var(--sgh-field);font-size:14px;font-weight:500;text-decoration:none;transition:transform .25s cubic-bezier(.2,.7,.2,1),box-shadow .25s}" +
  ".sgh-cta:hover{transform:translateY(-2px);box-shadow:0 12px 26px -10px rgba(0,0,0,.45)}" +
  ".sgh-cta svg{transition:transform .25s}" +
  ".sgh-cta:hover svg{transform:translateX(3px)}" +
  ".sgh-secondary{display:inline-flex;align-items:center;gap:6px;font-size:14px;font-weight:500;color:var(--sgh-ink);text-decoration:none;border-bottom:1px solid color-mix(in oklab,var(--sgh-ink) 32%,transparent);padding-bottom:2px;transition:border-color .2s}" +
  ".sgh-secondary:hover{border-color:var(--sgh-ink)}" +
  ".sgh-meta{font-size:12px;color:color-mix(in oklab,var(--sgh-ink) 54%,var(--sgh-field));letter-spacing:.01em}" +
  ".sgh-in{animation:sgh-rise .9s cubic-bezier(.2,.7,.2,1) both;animation-delay:var(--d,0s)}" +
  ".sgh-drop{animation:sgh-drop 1.15s cubic-bezier(.2,.75,.25,1.08) both;animation-delay:var(--d,0s)}" +
  ".sgh-fade{animation:sgh-fade 1.2s ease both;animation-delay:var(--d,0s)}" +
  "@keyframes sgh-rise{from{opacity:0;transform:translateY(14px);filter:blur(6px)}to{opacity:1;transform:none;filter:none}}" +
  "@keyframes sgh-drop{0%{opacity:0;transform:translateY(-38px) scale(.94)}60%{opacity:1}100%{opacity:1;transform:none}}" +
  "@keyframes sgh-fade{from{opacity:0}to{opacity:1}}" +
  "@keyframes sgh-bob{0%,100%{transform:translateY(0)}50%{transform:translateY(calc(var(--sgh-ph) * -.025))}}" +
  "@keyframes sgh-shade{0%,100%{transform:scaleX(1);opacity:1}50%{transform:scaleX(.9);opacity:.75}}" +
  "@keyframes sgh-glint{0%,62%{background-position:120% 0}100%{background-position:-20% 0}}" +
  "@keyframes sgh-drift{from{transform:translateX(-12cqw)}to{transform:translateX(112cqw)}}" +
  "@container (max-width:720px){" +
  ".sgh-links{display:none}" +
  ".sgh-row{flex-direction:column;top:calc(50cqh - var(--sgh-ph) * .12);gap:clamp(10px,1.6cqh,14px)}" +
  ".sgh-l span,.sgh-r span{transform:none}" +
  ".sgh-eyebrow{top:calc(50cqh - var(--sgh-ph) * .5 - var(--sgh-fs) * 1.5 - 7cqh)}" +
  ".sgh-copy{top:calc(50cqh + var(--sgh-ph) * .42 + var(--sgh-fs) * 1.35 + 3.5cqh)}" +
  "}" +
  "@media (prefers-reduced-motion:reduce){.sgh-in,.sgh-drop,.sgh-fade,.sgh-float,.sgh-shadow,.sgh-glint,.sgh-cloud{animation:none}.sgh-half span{transition:none}}"

const CLOUDS = [
  { top: 8, w: 34, h: 12, dur: 140, delay: -30 },
  { top: 22, w: 46, h: 15, dur: 190, delay: -120 },
  { top: 4, w: 26, h: 9, dur: 120, delay: -80 },
  { top: 30, w: 38, h: 11, dur: 220, delay: -10 },
  { top: 14, w: 22, h: 8, dur: 160, delay: -150 },
]

export default function SplitGapHero({
  brand = "UsageAI Bar",
  brandIcon,
  links = [
    { label: "Tour", href: "#tour" },
    { label: "Features", href: "#features" },
    { label: "Rules", href: "#rules" },
    { label: "Download", href: "#download" },
  ],
  navRight,
  eyebrow = "macOS · Linux · Windows",
  left = "Every token.",
  right = "Priced live.",
  body = "Reads local logs of Claude Code, Codex, Antigravity and Gemini CLI to show tokens, API list-price equivalent and active time right in your menu bar.",
  ctaLabel = "Download",
  ctaHref = "#download",
  secondaryCta,
  meta,
  product = "/hero-panel-en.webp",
  productAlt = "UsageAI Bar panel",
  sky = ["#3f8ec4", "#84c0e2", "#e2ecef"],
  field = "#ebe9e5",
  ink = "#151514",
  height = "100svh",
  className = "",
}: SplitGapHeroProps) {
  const rootRef = useRef<HTMLDivElement | null>(null)

  useEffect(() => {
    const root = rootRef.current
    if (!root) return
    const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches
    if (reduced) return
    let tx = 0
    let ty = 0
    let x = 0
    let y = 0
    let raf = 0
    let visible = true

    const onMove = (e: PointerEvent) => {
      const r = root.getBoundingClientRect()
      tx = ((e.clientX - r.left) / r.width) * 2 - 1
      ty = ((e.clientY - r.top) / r.height) * 2 - 1
    }
    const onLeave = () => {
      tx = 0
      ty = 0
    }
    const tick = () => {
      raf = 0
      x += (tx - x) * 0.07
      y += (ty - y) * 0.07
      root.style.setProperty("--sgh-px", x.toFixed(4))
      root.style.setProperty("--sgh-py", y.toFixed(4))
      if (visible && (Math.abs(tx - x) > 0.0005 || Math.abs(ty - y) > 0.0005)) {
        raf = requestAnimationFrame(tick)
      }
    }
    const kick = () => {
      if (!raf && visible) raf = requestAnimationFrame(tick)
    }
    const move = (e: PointerEvent) => {
      onMove(e)
      kick()
    }
    const leave = () => {
      onLeave()
      kick()
    }
    const io = new IntersectionObserver(([en]) => {
      visible = en.isIntersecting
      if (visible) kick()
    })
    io.observe(root)
    root.addEventListener("pointermove", move)
    root.addEventListener("pointerleave", leave)
    return () => {
      io.disconnect()
      root.removeEventListener("pointermove", move)
      root.removeEventListener("pointerleave", leave)
      cancelAnimationFrame(raf)
    }
  }, [])

  const vars = {
    height: typeof height === "number" ? `${height}px` : height,
    minHeight: "680px",
    "--sgh-s1": sky[0],
    "--sgh-s2": sky[1],
    "--sgh-s3": sky[2],
    "--sgh-field": field,
    "--sgh-ink": ink,
    "--sgh-muted": `color-mix(in oklab, ${ink} 72%, ${field})`,
    "--sgh-ph": "min(44cqh, 34cqw)",
    "--sgh-ar": "0.634",
    "--sgh-fs":
      "clamp(26px, min(6.8cqw, 11.8cqh, (88cqw - min(44cqh, 34cqw) * 0.634 - 2 * clamp(14px, 2.4cqw, 40px)) / " +
      ((left.length + right.length) * 0.352).toFixed(2) +
      "), 146px)",
    "--sgh-gap": "clamp(14px, 2.4cqw, 40px)",
    "--sgh-px": "0",
    "--sgh-py": "0",
  } as CSSProperties

  return (
    <section
      id="top"
      ref={rootRef}
      className={`sgh-root ${className}`}
      style={vars}
      aria-label={`${left} ${right}`}
    >
      <style>{CSS}</style>

      <div className="sgh-sky sgh-fade" style={{ ["--d" as string]: "0s" }} aria-hidden>
        {CLOUDS.map((c, i) => (
          <span
            key={i}
            className="sgh-cloud"
            style={{
              top: `${c.top}cqh`,
              width: `${c.w}cqw`,
              height: `${c.h}cqh`,
              animationDuration: `${c.dur}s`,
              animationDelay: `${c.delay}s`,
            }}
          />
        ))}
      </div>
      <div className="sgh-field" aria-hidden />

      <nav className="sgh-nav sgh-in" style={{ ["--d" as string]: "0.15s" }}>
        <a className="sgh-brand" href="#top">
          {brandIcon && <img src={brandIcon} alt="" width={24} height={24} />}
          <span lang="en">{brand}</span>
        </a>
        <div className="sgh-links">
          {links.map((l) => (
            <a key={l.label} href={l.href}>
              {l.label}
            </a>
          ))}
        </div>
        {navRight && <div className="sgh-nav-right">{navRight}</div>}
      </nav>

      <div className="sgh-eyebrow sgh-in" style={{ ["--d" as string]: "0.3s" }}>
        {eyebrow}
      </div>

      <h1 className="sgh-row" style={{ margin: 0 }}>
        <span className="sgh-half sgh-l sgh-in" style={{ ["--d" as string]: "0.8s" }}>
          <span>{left}</span>
        </span>
        <span className="sgh-prod sgh-drop" style={{ ["--d" as string]: "0.4s" }}>
          <span className="sgh-shadow" aria-hidden />
          <span className="sgh-float">
            <span className="sgh-tilt">
              <img src={product} alt={productAlt} width={558} height={880} draggable={false} />
              <span
                className="sgh-glint"
                style={{ WebkitMaskImage: `url(${product})`, maskImage: `url(${product})` }}
                aria-hidden
              />
            </span>
          </span>
        </span>
        <span className="sgh-half sgh-r sgh-in" style={{ ["--d" as string]: "1.15s" }}>
          <span>{right}</span>
        </span>
      </h1>

      <div className="sgh-copy">
        <p className="sgh-in" style={{ ["--d" as string]: "1.5s" }}>
          {body}
        </p>
        <div className="sgh-actions sgh-in" style={{ ["--d" as string]: "1.8s" }}>
          <a className="sgh-cta" href={ctaHref}>
            {ctaLabel}
            <ArrowRight size={15} strokeWidth={2} aria-hidden />
          </a>
          {secondaryCta && (
            <a className="sgh-secondary" href={secondaryCta.href}>
              {secondaryCta.label}
            </a>
          )}
        </div>
        {meta && (
          <div className="sgh-meta sgh-in" style={{ ["--d" as string]: "1.95s" }}>
            {meta}
          </div>
        )}
      </div>
    </section>
  )
}
