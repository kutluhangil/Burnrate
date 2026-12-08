#!/usr/bin/env node
/**
 * Bakes Lottie JSON files from assets/lottie/ into transparent horizontal Retina
 * sprite strips and manifests for macOS, Linux and Windows.
 *
 * Usage: node scripts/bake-lottie.mjs
 */
import fs from 'node:fs/promises';
import os from 'node:os';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from '../site/node_modules/playwright/index.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const LOTTIE_CDN = 'https://cdnjs.cloudflare.com/ajax/libs/lottie-web/5.12.2/lottie.min.js';
const LOTTIE_CACHE = path.join(os.tmpdir(), 'lottie-web-5.12.2.min.js');
const FRAME_HEIGHT = 88; // 44pt @2x Retina, scales cleanly to 22pt, 22px, 32px, 44px.
const HEADROOM = 0.25; // space above the body, as a share of the body's height

const CLIPS = [
  { id: 'claude', file: 'assets/lottie/claude.json' },
  { id: 'claude-sleep', file: 'assets/lottie/claude-sleep.json' },
];

const ROUTING = {
  idle: 'claude-sleep',
  defaultWorking: 'claude',
  working: {
    claude: 'claude',
  },
};

function percentile(values, p) {
  const sorted = [...values].sort((a, b) => a - b);
  return sorted[Math.min(sorted.length - 1, Math.floor(p * sorted.length))];
}

// The body's top: effects drawn above it (the sleep cap, "Zzz", the hammer) show in many but not
// all frames, so the frames without them, where the top edge is lowest, give the body.
const bodyTop = (bounds) => percentile(bounds.tops.length ? bounds.tops : [bounds.minY], 0.9);

async function loadLottieScript() {
  try {
    return await fs.readFile(LOTTIE_CACHE, 'utf8');
  } catch {
    const res = await fetch(LOTTIE_CDN);
    if (!res.ok) throw new Error(`Failed to fetch lottie-web: ${res.status}`);
    const code = await res.text();
    await fs.writeFile(LOTTIE_CACHE, code, 'utf8');
    return code;
  }
}

async function setupClipPage(page, lottieCode, animData, canvasW, canvasH) {
  await page.setContent(`<!doctype html><html><body style="margin:0;background:transparent">
    <style id="fonts"></style>
    <div id="stage" style="width:${canvasW}px;height:${canvasH}px"></div>
    <canvas id="out"></canvas>
  </body></html>`);
  await page.addScriptTag({ content: lottieCode });

  await page.evaluate(
    async ({ data }) => {
      for (const f of data.fonts?.list || []) {
        if (typeof f.fPath !== 'string' || !f.fPath.startsWith('data:')) continue;
        for (const family of new Set([f.fFamily, f.fName].filter(Boolean))) {
          const ff = new FontFace(family, `url(${f.fPath})`);
          await ff.load();
          document.fonts.add(ff);
        }
      }
      await document.fonts.ready;
      const animData = structuredClone(data);
      if (animData.fonts?.list) {
        animData.fonts.list = animData.fonts.list.map((f) => ({ ...f, fPath: '', origin: 0 }));
      }
      const stage = document.getElementById('stage');
      window.__anim = window.lottie.loadAnimation({
        container: stage,
        renderer: 'canvas',
        loop: false,
        autoplay: false,
        animationData: animData,
        rendererSettings: { clearCanvas: true, preserveAspectRatio: 'xMidYMid meet' },
      });
      await new Promise((resolve) => {
        if (window.__anim.isLoaded) return resolve();
        window.__anim.addEventListener('DOMLoaded', resolve);
        setTimeout(resolve, 1000);
      });
    },
    { data: animData },
  );
}

async function measureBounds(page, totalFrames, canvasW, canvasH) {
  return page.evaluate(
    ({ count, w, h }) => {
      const anim = window.__anim;
      const canvas = document.querySelector('#stage canvas');
      const ctx = canvas.getContext('2d', { willReadFrequently: true });
      let minX = w, minY = h, maxX = -1, maxY = -1;
      const tops = [];
      for (let f = 0; f < count; f++) {
        anim.goToAndStop(f, true);
        const data = ctx.getImageData(0, 0, canvas.width, canvas.height).data;
        let top = -1;
        for (let y = 0; y < canvas.height; y++) {
          const row = y * canvas.width * 4;
          for (let x = 0; x < canvas.width; x++) {
            if (data[row + x * 4 + 3] > 8) {
              if (top < 0) top = y;
              if (x < minX) minX = x;
              if (x > maxX) maxX = x;
              if (y < minY) minY = y;
              if (y > maxY) maxY = y;
            }
          }
        }
        if (top >= 0) tops.push(top / canvas.height);
      }
      return {
        minX: minX / canvas.width,
        minY: minY / canvas.height,
        maxX: (maxX + 1) / canvas.width,
        maxY: (maxY + 1) / canvas.height,
        tops,
      };
    },
    { count: totalFrames, w: canvasW, h: canvasH },
  );
}

async function renderStrip(page, totalFrames, cropNorm, frameW, frameH) {
  const dataURL = await page.evaluate(
    ({ count, crop, fw, fh }) => {
      const anim = window.__anim;
      const src = document.querySelector('#stage canvas');
      const out = document.getElementById('out');
      out.width = fw * count;
      out.height = fh;
      const octx = out.getContext('2d');
      octx.clearRect(0, 0, out.width, out.height);
      octx.imageSmoothingEnabled = true;
      octx.imageSmoothingQuality = 'high';

      const sx = crop.minX * src.width;
      const sy = crop.minY * src.height;
      const sw = (crop.maxX - crop.minX) * src.width;
      const sh = (crop.maxY - crop.minY) * src.height;

      for (let f = 0; f < count; f++) {
        anim.goToAndStop(f, true);
        octx.drawImage(src, sx, sy, sw, sh, f * fw, 0, fw, fh);
      }
      return out.toDataURL('image/png');
    },
    { count: totalFrames, crop: cropNorm, fw: frameW, fh: frameH },
  );
  return Buffer.from(dataURL.split(',')[1], 'base64');
}

async function writeOutputs(strips, manifest) {
  const macDir = path.join(ROOT, 'app/Packages/UsageKit/Sources/UsageUI/Resources');
  const linuxDir = path.join(ROOT, 'linux/burnrate/tray/assets');
  const winDir = path.join(ROOT, 'windows/sprites');
  await Promise.all([
    fs.mkdir(macDir, { recursive: true }),
    fs.mkdir(linuxDir, { recursive: true }),
    fs.mkdir(winDir, { recursive: true }),
  ]);

  const json = JSON.stringify(manifest, null, 2) + '\n';
  await Promise.all([
    fs.writeFile(path.join(macDir, 'sprites-manifest.json'), json),
    fs.writeFile(path.join(linuxDir, 'manifest.json'), json),
    fs.writeFile(path.join(winDir, 'manifest.json'), json),
  ]);

  for (const [id, png] of Object.entries(strips)) {
    await Promise.all([
      fs.writeFile(path.join(macDir, `sprite-${id}.png`), png),
      fs.writeFile(path.join(linuxDir, `${id}.png`), png),
      fs.writeFile(path.join(winDir, `${id}.png`), png),
    ]);
  }
}

async function renderContactSheet(page, clipsMeta, strips, outPath) {
  const payload = clipsMeta.map((c) => ({
    id: c.id,
    frames: c.frames,
    fw: c.width,
    fh: c.height,
    url: `data:image/png;base64,${strips[c.id].toString('base64')}`,
  }));

  const dataUrl = await page.evaluate(async (clips) => {
    const imgs = await Promise.all(
      clips.map(
        (c) =>
          new Promise((resolve) => {
            const img = new Image();
            img.onload = () => resolve({ ...c, img });
            img.src = c.url;
          }),
      ),
    );
    const cols = 6;
    const cellW = 136;
    const rowH = 92;
    const left = 120;
    const canvas = document.createElement('canvas');
    canvas.width = left + cols * cellW + 24;
    canvas.height = imgs.length * rowH + 40;
    const ctx = canvas.getContext('2d');
    ctx.fillStyle = '#1c1c1f';
    ctx.fillRect(0, 0, canvas.width, canvas.height);
    ctx.font = 'bold 13px monospace';
    ctx.fillStyle = '#e4e4e7';

    imgs.forEach((c, r) => {
      const y = 24 + r * rowH;
      ctx.fillStyle = '#e4e4e7';
      ctx.fillText(c.id, 16, y + 48);
      for (let i = 0; i < cols; i++) {
        const f = Math.min(c.frames - 1, Math.round((i * (c.frames - 1)) / (cols - 1)));
        const x = left + i * cellW;
        ctx.fillStyle = '#2c2c30';
        ctx.beginPath();
        ctx.roundRect(x, y + 8, cellW - 10, 74, 10);
        ctx.fill();
        const aspect = c.fw / c.fh;
        const h44 = 44;
        const w44 = Math.round(h44 * aspect);
        ctx.drawImage(c.img, f * c.fw, 0, c.fw, c.fh, x + 10, y + 22, w44, h44);
        const h22 = 22;
        const w22 = Math.round(h22 * aspect);
        ctx.drawImage(c.img, f * c.fw, 0, c.fw, c.fh, x + 14 + w44 + 8, y + 33, w22, h22);
      }
    });
    return canvas.toDataURL('image/png');
  }, payload);

  await fs.mkdir(path.dirname(outPath), { recursive: true });
  await fs.writeFile(outPath, Buffer.from(dataUrl.split(',')[1], 'base64'));
}

async function main() {
  const lottieCode = await loadLottieScript();
  const browser = await chromium.launch({ headless: true });
  const page = await browser.newPage({ deviceScaleFactor: 1 });

  try {
    const loaded = [];
    for (const clip of CLIPS) {
      const raw = JSON.parse(await fs.readFile(path.join(ROOT, clip.file), 'utf8'));
      const totalFrames = Math.max(1, Math.round((raw.op ?? 1) - (raw.ip ?? 0)));
      const fps = Number(raw.fr || 12);
      const scale = Math.min(1, 680 / (raw.w || 680));
      const cw = Math.max(160, Math.round((raw.w || 680) * scale));
      const ch = Math.max(160, Math.round((raw.h || 680) * scale));
      await setupClipPage(page, lottieCode, raw, cw, ch);
      const bounds = await measureBounds(page, totalFrames, cw, ch);
      loaded.push({ ...clip, raw, totalFrames, fps, cw, ch, bounds });
      console.log(
        `${clip.id}: ${raw.w}x${raw.h} @${fps}fps (${totalFrames}f) bounds=[${bounds.minX.toFixed(3)}, ${bounds.minY.toFixed(3)} .. ${bounds.maxX.toFixed(3)}, ${bounds.maxY.toFixed(3)}] bodyTop=${bodyTop(bounds).toFixed(3)}`,
      );
    }

    const strips = {};
    const clipsMeta = {};
    const metaList = [];

    for (const item of loaded) {
      const g = item.bounds;
      // Crop to the body, not to the union of every frame: effects keep a little headroom and may
      // be cut, so the body fills the menu bar.
      const top = bodyTop(g);
      const bodyH = g.maxY - top;
      const padX = (g.maxX - g.minX) * 0.03;
      const crop = {
        minX: Math.max(0, g.minX - padX),
        minY: Math.max(g.minY, top - bodyH * HEADROOM),
        maxX: Math.min(1, g.maxX + padX),
        maxY: Math.min(1, g.maxY + bodyH * 0.03),
      };
      const pixelW = (crop.maxX - crop.minX) * item.raw.w;
      const pixelH = (crop.maxY - crop.minY) * item.raw.h;
      const frameH = FRAME_HEIGHT;
      const frameW = Math.max(frameH, Math.round(frameH * (pixelW / pixelH)));

      const renderScale = Math.max(frameH / pixelH, 0.25);
      const rw = Math.max(320, Math.round(item.raw.w * renderScale));
      const rh = Math.max(320, Math.round(item.raw.h * renderScale));
      await setupClipPage(page, lottieCode, item.raw, rw, rh);
      strips[item.id] = await renderStrip(page, item.totalFrames, crop, frameW, frameH);
      const meta = { frames: item.totalFrames, fps: item.fps, width: frameW, height: frameH };
      clipsMeta[item.id] = meta;
      metaList.push({ id: item.id, ...meta });
      console.log(`baked ${item.id}: strip ${frameW * item.totalFrames}x${frameH} (${frameW}x${frameH}/frame, aspect=${(frameW / frameH).toFixed(2)})`);
    }

    const manifest = { ...ROUTING, clips: clipsMeta };
    await writeOutputs(strips, manifest);

    const previewOut = process.env.LOTTIE_PREVIEW_OUT;
    if (previewOut) {
      await renderContactSheet(page, metaList, strips, previewOut);
      console.log(`preview saved: ${previewOut}`);
    }
  } finally {
    await browser.close();
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
