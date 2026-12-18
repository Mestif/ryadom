import './sync.mjs';
import { existsSync, mkdirSync, rmSync, readFileSync, mkdtempSync, writeFileSync } from 'node:fs';
import { execFileSync } from 'node:child_process';
import { tmpdir } from 'node:os';
import { resolve } from 'node:path';
import { bundle } from '@remotion/bundler';
import { getCompositions, renderFrames, renderStill, openBrowser } from '@remotion/renderer';

const langArg = process.argv.find((arg) => arg.startsWith('--lang='));
const onlyLang = langArg?.slice(7);
const selected = process.argv.slice(2).filter((arg) => !arg.startsWith('--'));
const preview = process.argv.includes('--preview');
const check = process.argv.includes('--check');
const drafts = process.argv.includes('--drafts');
const dir = preview ? 'out/preview' : check ? 'out/check' : drafts ? 'out/drafts' : 'out';
mkdirSync(dir, { recursive: true });
const serveUrl = await bundle({ entryPoint: resolve('src/index.ts'), publicDir: resolve('recordings') });
const chrome = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
const puppeteerInstance = await openBrowser('chrome', {
  chromiumOptions: { gl: 'swiftshader' },
  browserExecutable: existsSync(chrome) ? chrome : null,
});
try {
  const options = { serveUrl, puppeteerInstance };
  const compositions = await getCompositions(serveUrl, { puppeteerInstance });
  // English and Spanish videos go to en/ and es/ next to the Russian ones; --lang=en renders one language.
  const videos = compositions.filter(
    (c) => c.id !== 'StyleTest' && !c.id.startsWith('Cover-') && (!onlyLang || (c.props.lang ?? 'ru') === onlyLang),
  );
  const folder = (composition) => {
    const lang = composition.props.lang ?? 'ru';
    const path = lang === 'ru' ? dir : dir + '/' + lang;
    mkdirSync(path, { recursive: true });
    return path;
  };
  for (const id of selected) if (!videos.some((c) => c.id === id)) throw Error('Unknown video ' + id);
  async function still(id, name, frame = 0) {
    console.log(name);
    const composition = compositions.find((c) => c.id === id);
    await renderStill({
      ...options,
      composition,
      frame,
      output: folder(composition) + '/' + name + '.png',
      imageFormat: 'png',
    });
  }
  if (preview) {
    const suffix = onlyLang && onlyLang !== 'ru' ? '-' + onlyLang : '';
    for (const [scene, frame] of Object.entries({
      1: 262,
      3: 823,
      5: 1790,
      6: 2383,
      intro: 156,
      2: 630,
      4: 1220,
      8: 1545,
      7: 2781,
      outro: 3153,
      macro: 510,
      widgets: 2893,
      banner: 2180,
      relay: 2511,
      slide: 1104,
    })) {
      await still('Main' + suffix, 'Main-' + scene + suffix, frame);
    }
    await still('Loop-1-light' + suffix, 'Loop-1-light' + suffix, 110);
    await still('Loop-6-evening-clean' + suffix, 'Loop-6-evening-clean' + suffix, 270);
    for (const theme of ['light', 'evening'])
      await still('Loop-7-' + theme + suffix, 'Widgets-' + theme + suffix, 180);
  } else {
    for (const composition of videos) {
      const id = composition.id;
      if (selected.length && !selected.includes(id)) continue;
      if (drafts && !/^(Main|Loop-1-light)(-en|-es)?$/.test(id)) continue;
      if (check && id.startsWith('Loop-')) {
        await still(id, id + '-first', 0);
        await still(id, id + '-last', composition.durationInFrames - 1);
        if (
          !readFileSync(folder(composition) + '/' + id + '-first.png').equals(
            readFileSync(folder(composition) + '/' + id + '-last.png'),
          )
        )
          throw Error(id + ' has a seam');
      }
      if (check && id !== 'Loop-1-light' + (composition.props.lang === 'ru' ? '' : '-' + composition.props.lang)) continue;
      await still('Cover-' + id, id);
      // Both encoders consume the same frames, including every motion blur sample.
      const frames = mkdtempSync(resolve(tmpdir(), 'ryadom-'));
      try {
        const inputProps = id.startsWith('Main') ? { link: process.env.PROMO_LINK ?? '' } : {};
        await renderFrames({
          ...options,
          composition: { ...composition, props: { ...composition.props, ...inputProps } },
          inputProps,
          concurrency: id.startsWith('Main') ? 1 : 3,
          outputDir: null,
          imageFormat: 'jpeg',
          jpegQuality: 98,
          ...(check ? { frameRange: [170, 181] } : {}),
          onFrameBuffer: (buffer, frame) =>
            writeFileSync(resolve(frames, String(frame).padStart(5, '0') + '.jpg'), buffer),
          onStart: () => console.log(id),
          onFrameUpdate: (n) => {
            if (n % 120 === 0) console.log(id, n);
          },
        });
        const base = [
          '-loglevel',
          'error',
          '-y',
          '-framerate',
          '60',
          '-pattern_type',
          'glob',
          '-i',
          frames + '/*.jpg',
          '-pix_fmt',
          'yuv420p',
        ];
        const output = folder(composition) + '/' + id;
        execFileSync('ffmpeg', [
          ...base,
          '-c:v',
          'libx264',
          '-preset',
          'veryfast',
          '-crf',
          '15',
          '-movflags',
          '+faststart',
          output + '.mp4',
        ]);
        if (!drafts)
          execFileSync('ffmpeg', [
            ...base,
            '-c:v',
            'libvpx-vp9',
            '-crf',
            '25',
            '-b:v',
            '0',
            '-row-mt',
            '1',
            '-cpu-used',
            '4',
            '-threads',
            '6',
            output + '.webm',
          ]);
      } finally {
        rmSync(frames, { recursive: true, force: true });
      }
    }
  }
} finally {
  await puppeteerInstance.close({ silent: true });
  rmSync(serveUrl, { recursive: true, force: true });
}
