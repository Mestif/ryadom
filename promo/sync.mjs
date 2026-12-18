import { mkdirSync, existsSync, copyFileSync, readFileSync, writeFileSync, readdirSync } from 'node:fs';
import { join, resolve } from 'node:path';

// Russian recordings sit at the top of the folder, English and Spanish ones in en/ and es/.
// Manifest keys: `today-light`, `en/today-light`, `es/today-light`.
const dir = 'recordings';
const source = process.env.RECORDINGS_DIR || '/tmp/ryadom-promo/recordings';
export const manifest = {};
for (const sub of ['', 'en', 'es']) {
  const local = join(dir, sub);
  mkdirSync(local, { recursive: true });
  for (const folder of [local, join(source, sub)]) {
    if (!existsSync(folder)) continue;
    for (const file of readdirSync(folder)) {
      if (!/^[a-z0-9-]+-(light|evening)\.json$/.test(file)) continue;
      const id = file.slice(0, -5);
      const video = id + '.mp4';
      if (!existsSync(join(folder, video))) continue;
      const data = JSON.parse(readFileSync(join(folder, file), 'utf8'));
      if (data.width !== 1206 || data.height !== 2622 || data.fps !== 60 || !(data.duration > 0))
        throw Error(join(sub, file));
      if (resolve(folder) !== resolve(local)) {
        for (const name of [video, file]) copyFileSync(join(folder, name), join(local, name));
      }
      manifest[sub ? sub + '/' + id : id] = data;
    }
  }
}
writeFileSync(join(dir, 'manifest.json'), JSON.stringify(manifest));
console.log('Записи:', Object.keys(manifest).join(', ') || 'пока нет');
