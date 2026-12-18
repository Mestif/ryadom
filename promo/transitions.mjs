// Renders the transition samples A–D to out/transitions (no full render).
// node transitions.mjs [--still] [A B …]
import './sync.mjs';
import { existsSync, mkdirSync, rmSync } from 'node:fs';
import { resolve } from 'node:path';
import { bundle } from '@remotion/bundler';
import { openBrowser, selectComposition, renderStill, renderMedia } from '@remotion/renderer';

const out = 'out/transitions';
mkdirSync(out, { recursive: true });
const picked = process.argv.slice(2).filter((a) => /^[A-D]$/.test(a));
const variants = picked.length ? picked : ['A', 'B', 'C', 'D'];
const serveUrl = await bundle({ entryPoint: resolve('src/index.ts'), publicDir: resolve('recordings') });
const chrome = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const puppeteerInstance = await openBrowser('chrome', {
  browserExecutable: existsSync(chrome) ? chrome : null,
  chromiumOptions: { gl: 'swiftshader' },
});
try {
  const shared = { serveUrl, puppeteerInstance };
  for (const v of variants) {
    const composition = await selectComposition({ ...shared, id: 'Transition-' + v });
    // Before, middle and after the transition (frames 120–168).
    for (const frame of [100, 144, 200]) {
      await renderStill({ ...shared, composition, frame, imageFormat: 'png', output: `${out}/${v}-${frame}.png` });
    }
    if (process.argv.includes('--still')) continue;
    console.log(v);
    await renderMedia({
      ...shared,
      composition,
      codec: 'h264',
      crf: 15,
      concurrency: 1,
      jpegQuality: 98,
      outputLocation: `${out}/${v}.mp4`,
    });
  }
} finally {
  await puppeteerInstance.close({ silent: true });
  rmSync(serveUrl, { recursive: true, force: true });
}
