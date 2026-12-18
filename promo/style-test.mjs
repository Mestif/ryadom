import { manifest } from './sync.mjs';
import { bundle } from '@remotion/bundler';
import { openBrowser, selectComposition, renderStill, renderMedia } from '@remotion/renderer';
import { existsSync, mkdirSync, rmSync } from 'node:fs';
import { resolve } from 'node:path';
for (const scene of ['today', 'expense', 'inbox'])
  if (!manifest[scene + '-light']) throw Error('Missing recording ' + scene);
const out = 'out/style-test';
mkdirSync(out, { recursive: true });
const serveUrl = await bundle({ entryPoint: resolve('src/index.ts'), publicDir: resolve('recordings') });
const chrome = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const puppeteerInstance = await openBrowser('chrome', {
  browserExecutable: existsSync(chrome) ? chrome : null,
  chromiumOptions: { gl: 'swiftshader' },
});
try {
  const shared = { serveUrl, puppeteerInstance };
  const composition = await selectComposition({ ...shared, id: 'StyleTest' });
  const frames = process.argv
    .slice(2)
    .filter((arg) => /^\d+$/.test(arg))
    .map(Number);
  for (const frame of frames.length ? frames : [156, 262, 510, 630, 727, 823]) {
    console.log(frame);
    await renderStill({
      ...shared,
      composition,
      frame,
      imageFormat: 'png',
      output: out + '/' + frame + '.png',
    });
  }
  if (!process.argv.includes('--still')) {
    let next = 0;
    await renderMedia({
      ...shared,
      composition,
      codec: 'h264',
      crf: 15,
      concurrency: 1,
      jpegQuality: 98,
      outputLocation: out + '/StyleTest.mp4',
      onProgress: ({ progress }) => {
        if (progress >= next) {
          console.log(Math.round(progress * 100) + '%');
          next += 0.025;
        }
      },
    });
  }
} finally {
  await puppeteerInstance.close({ silent: true });
  rmSync(serveUrl, { recursive: true, force: true });
}
