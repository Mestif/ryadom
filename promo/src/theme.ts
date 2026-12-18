import { loadFont as loadSerif } from '@remotion/google-fonts/SourceSerif4';
import { loadFont as loadInter } from '@remotion/google-fonts/Inter';

// Colors mirror Ryadom/Design.swift (Palette).
export const palette = {
  paper: '#F5F1E8',
  card: '#FFFCF5',
  ink: '#1B3029',
  muted: '#526158',
  forest: '#1F3B31',
  lime: '#DCEB9D',
  line: '#E2DFD3',
  lilac: '#EAE5F0',
  peach: '#F4DEC8',
  mint: '#E3EAD6',
};

export const serif = loadSerif('normal', {
  weights: ['500', '600'],
  subsets: ['cyrillic', 'latin'],
}).fontFamily;
export const sans = loadInter('normal', {
  weights: ['400', '500', '600'],
  subsets: ['cyrillic', 'latin'],
}).fontFamily;

export const FPS = 60;
export const WIDTH = 1920;
export const HEIGHT = 1080;

export type ThemeName = 'light' | 'evening';

/** Canvas and frame colors per theme. The evening values follow the app's evening palette. */
export type Theme = {
  name: ThemeName;
  bg: string;
  ink: string;
  muted: string;
  card: string;
  dotStroke: string;
  phoneBody: string;
  phoneEdge: string;
};

export const themes: Record<ThemeName, Theme> = {
  light: {
    name: 'light',
    bg: palette.paper,
    ink: palette.ink,
    muted: palette.muted,
    card: palette.card,
    dotStroke: palette.forest,
    phoneBody: '#1E2422',
    phoneEdge: '#3B4642',
  },
  evening: {
    name: 'evening',
    bg: '#282828',
    ink: '#EBDBB2',
    muted: '#BDAE93',
    card: '#383838',
    dotStroke: '#282828',
    phoneBody: '#3C3836',
    phoneEdge: '#504945',
  },
};
