export type Touch = {
  kind: 'tap' | 'drag' | 'type';
  t: number;
  x: number;
  y: number;
  toX: number;
  toY: number;
  duration: number;
};

import files from '../recordings/manifest.json';
import type { ThemeName } from './theme';
import type { Lang } from './i18n';

type Raw = {
  duration: number;
  touches: (Omit<Touch, 'kind' | 'toX' | 'toY'> & { kind: string; toX?: number; toY?: number })[];
  events?: { kind: string; t: number }[];
};
export type Recording = { file?: string; duration: number; touches: Touch[]; events?: Raw['events'] };
export function recording(id: string, theme: ThemeName, lang: Lang = 'ru'): Recording {
  const name = (lang === 'ru' ? '' : lang + '/') + id + '-' + theme;
  const raw = (files as Record<string, Raw>)[name];
  if (!raw)
    return {
      duration: 6,
      touches:
        id === 'expense'
          ? [{ kind: 'tap', x: 0.72, y: 0.38, toX: 0.72, toY: 0.38, t: 2.4, duration: 0.1 }]
          : [],
    };
  return {
    file: name + '.mp4',
    duration: raw.duration,
    events: raw.events,
    touches: raw.touches.map((t) => ({
      ...t,
      kind: t.kind === 'typing' ? 'type' : t.kind === 'swipe' ? 'drag' : 'tap',
      x: t.x / 1206,
      y: t.y / 2622,
      toX: (t.toX ?? t.x) / 1206,
      toY: (t.toY ?? t.y) / 2622,
    })),
  };
}

/**
 * Times in the edits are written against the Russian recordings. A recording in another language is
 * the same script filmed again, so its moments are found by its touches and events: between two of
 * them the time is stretched linearly, before the first and after the last it keeps the offset.
 */
export function alignTime(id: string, theme: ThemeName, lang: Lang, time: number): number {
  if (lang === 'ru') return time;
  const marks = (rec: Recording) =>
    [...rec.touches.map((t) => t.t), ...(rec.events ?? []).filter((e) => e.kind !== 'remote').map((e) => e.t)].sort(
      (a, b) => a - b,
    );
  const ru = recording(id, theme);
  const other = recording(id, theme, lang);
  if (!ru.file || !other.file) return time;
  const from = [0, ...marks(ru)];
  const to = [0, ...marks(other)];
  if (from.length !== to.length) return time;
  let i = 1;
  while (i < from.length && from[i] < time) i++;
  if (i === from.length) return Math.min(other.duration - 1 / 60, time + to[i - 1] - from[i - 1]);
  const p = (time - from[i - 1]) / (from[i] - from[i - 1]);
  return to[i - 1] + p * (to[i] - to[i - 1]);
}

export const scenes = [
  { id: 'today', loop: 6 },
  { id: 'expense', loop: 9 },
  { id: 'inbox', loop: 9 },
  { id: 'reports', loop: 8 },
  { id: 'reminder', loop: 11 },
  { id: 'lists', loop: 9 },
  { id: 'widgets', loop: 6 },
];
