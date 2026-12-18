// Quick PNG stills of one composition: node scripts/stills.mjs Main 100 1104 …  → out/stills/
import '../sync.mjs';
import { existsSync, mkdirSync, rmSync } from 'node:fs';
import { resolve } from 'node:path';
import { bundle } from '@remotion/bundler';
import { openBrowser, selectComposition, renderStill } from '@remotion/renderer';

const [id, ...frames] = process.argv.slice(2);
const out = 'out/stills';
mkdirSync(out, { recursive: true });
const serveUrl = await bundle({ entryPoint: resolve('src/index.ts'), publicDir: resolve('recordings') });
const chrome = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const puppeteerInstance = await openBrowser('chrome', {
  browserExecutable: existsSync(chrome) ? chrome : null,
  chromiumOptions: { gl: 'swiftshader' },
});
try {
  const composition = await selectComposition({ serveUrl, puppeteerInstance, id });
  for (const frame of frames.map(Number))
    await renderStill({ serveUrl, puppeteerInstance, composition, frame, imageFormat: 'jpeg', output: `${out}/${id}-${frame}.jpg` });
} finally {
  await puppeteerInstance.close({ silent: true });
  rmSync(serveUrl, { recursive: true, force: true });
}
