import { Config } from '@remotion/cli/config';

// Recordings are produced by scripts/record.sh and are not committed.
Config.setPublicDir('./recordings');
Config.setVideoImageFormat('jpeg');
Config.setJpegQuality(95);

import { existsSync } from 'node:fs';
const chrome = '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome';
if (existsSync(chrome)) Config.setBrowserExecutable(chrome);
