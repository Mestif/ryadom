import type { Recording, Touch } from './scenes';

/**
 * XCUITest waits for the app to settle between taps, so raw recordings have
 * long pauses. An edit keeps the moments around touches near real speed and
 * fast-forwards the pauses so a scene fits its slot.
 */
export type Edit = {
  /** Source time (s) for an output time (s). */
  src: (tOut: number) => number;
  /** Output time (s) for a source time (s). */
  out: (tSrc: number) => number;
  /** Touches with times on the output timeline. */
  touches: Touch[];
  /** Output length the source content occupies (after it the last frame holds). */
  length: number;
};

const MAX_GAP_RATE = 5;

export const buildEdit = (rec: Recording, target: number, skip = 0): Edit => {
  // The notification arrives after saving. Leave time to read it instead of
  // compressing the entire tail of the recording into the last second.
  const push = rec.events?.find((event) => event.kind === 'push');
  if (push && push.t > skip && push.t < rec.duration && target > 3) {
    const tail = Math.min(2, rec.duration - push.t);
    const before = buildEdit(
      { ...rec, duration: push.t, events: [], touches: rec.touches.filter((t) => t.t < push.t) },
      target - tail,
      skip,
    );
    const start = before.length;
    const rate = (rec.duration - push.t) / tail;
    return {
      length: start + tail,
      touches: before.touches,
      src: (t) => (t < start ? before.src(t) : Math.min(rec.duration - 1 / 60, push.t + (t - start) * rate)),
      out: (t) => (t < push.t ? before.out(t) : start + (t - push.t) / rate),
    };
  }
  const end = rec.duration;
  const used = rec.touches.filter((t) => t.t >= skip);
  const spans: [number, number][] = [[skip, Math.min(end, skip + 0.45)]];
  used.forEach((t, i) => {
    const last = i === used.length - 1;
    const pre = t.kind === 'type' ? 0.1 : 0.3;
    const post = last ? 1.6 : t.kind === 'type' ? 0.3 : 0.6;
    spans.push([Math.max(skip, t.t - pre), Math.min(end, t.t + t.duration + post)]);
  });
  for (const event of rec.events ?? [])
    spans.push([Math.max(skip, event.t - 0.2), Math.min(end, event.t + 0.9)]);
  spans.sort((a, b) => a[0] - b[0]);
  const merged: [number, number][] = [];
  for (const s of spans) {
    const prev = merged[merged.length - 1];
    if (prev && s[0] <= prev[1]) prev[1] = Math.max(prev[1], s[1]);
    else merged.push([...s]);
  }

  const active = merged.reduce((sum, [a, b]) => sum + (b - a), 0);
  const gaps = end - skip - active;
  let activeRate = 1;
  let gapRate = 1;
  if (active + gaps > target) {
    if (target - active > gaps / MAX_GAP_RATE) {
      gapRate = gaps / (target - active);
    } else {
      activeRate = Math.max(1, active / Math.max(target * 0.65, target - gaps / MAX_GAP_RATE));
      gapRate = gaps ? gaps / (target - active / activeRate) : 1;
    }
  }

  // Knots: [outTime, srcTime]
  const knots: [number, number][] = [[0, skip]];
  let tOut = 0;
  let tSrc = skip;
  const advance = (to: number, rate: number) => {
    if (to <= tSrc) return;
    tOut += (to - tSrc) / rate;
    tSrc = to;
    knots.push([tOut, tSrc]);
  };
  for (const [a, b] of merged) {
    advance(a, gapRate);
    advance(b, activeRate);
  }
  advance(end, gapRate);

  const interp = (value: number, from: 0 | 1) => {
    const to = from === 0 ? 1 : 0;
    if (value <= knots[0][from]) return knots[0][to] + (value - knots[0][from]);
    for (let i = 1; i < knots.length; i++) {
      const [k0, k1] = [knots[i - 1], knots[i]];
      if (value <= k1[from]) return k0[to] + ((value - k0[from]) / (k1[from] - k0[from])) * (k1[to] - k0[to]);
    }
    return knots[knots.length - 1][to];
  };
  const src = (t: number) => Math.min(end - 1 / 60, Math.max(0, interp(t, 0)));
  const out = (t: number) => interp(t, 1);

  return {
    src,
    out,
    length: tOut,
    touches: used.map((t) => ({ ...t, t: out(t.t), duration: out(t.t + t.duration) - out(t.t) })),
  };
};

/** Edit from [outTime, srcTime] knots: linear between knots, clamped at the ends. */
const fromKnots = (knots: [number, number][], end: number, touches: Touch[]): Edit => {
  const interp = (value: number, from: 0 | 1) => {
    const to = from === 0 ? 1 : 0;
    if (value <= knots[0][from]) return knots[0][to];
    for (let i = 1; i < knots.length; i++) {
      const [k0, k1] = [knots[i - 1], knots[i]];
      if (value <= k1[from]) return k0[to] + ((value - k0[from]) / (k1[from] - k0[from])) * (k1[to] - k0[to]);
    }
    return knots[knots.length - 1][to];
  };
  const out = (t: number) => interp(t, 1);
  return {
    src: (t) => Math.min(end - 1 / 60, Math.max(0, interp(t, 0))),
    out,
    length: knots[knots.length - 1][0],
    touches: touches.map((t) => ({ ...t, t: out(t.t), duration: out(t.t + t.duration) - out(t.t) })),
  };
};

/**
 * A form filled in front of the viewer: from `from` (source s) to the push banner every
 * action plays at no more than `rate`, and only the idle pauses between actions are
 * compressed. The approach before `from` takes `lead` seconds, the banner keeps 2 s.
 */
export const buildFormEdit = (rec: Recording, target: number, from: number, rate = 1.25, lead = 1.5): Edit => {
  const push = rec.events?.find((event) => event.kind === 'push');
  const stop = push ? push.t : rec.duration;
  const tail = Math.min(2, rec.duration - stop);
  const head = buildEdit({ ...rec, duration: from, events: [], touches: rec.touches.filter((t) => t.t < from) }, lead);
  const form = rec.touches.filter((t) => t.t >= from && t.t < stop);
  const spans: [number, number][] = [];
  for (const t of form) {
    const span: [number, number] = [Math.max(from, t.t - 0.15), Math.min(stop, t.t + t.duration + 0.45)];
    const prev = spans[spans.length - 1];
    if (prev && span[0] <= prev[1]) prev[1] = Math.max(prev[1], span[1]);
    else spans.push(span);
  }
  const active = spans.reduce((sum, [a, b]) => sum + (b - a), 0);
  const budget = target - head.length - tail - active / rate;
  const gapRate = Math.max(1, (stop - from - active) / Math.max(0.1, budget));
  // Head knots, then alternating pauses (gapRate) and actions (rate), then the banner.
  const knots: [number, number][] = [];
  for (let i = 0; i <= 30; i++) {
    const t = (head.length * i) / 30;
    knots.push([t, head.src(t)]);
  }
  knots[knots.length - 1] = [head.length, from];
  let tOut = head.length;
  let tSrc = from;
  const advance = (to: number, r: number) => {
    if (to <= tSrc) return;
    tOut += (to - tSrc) / r;
    tSrc = to;
    knots.push([tOut, tSrc]);
  };
  for (const [a, b] of spans) {
    advance(a, gapRate);
    advance(b, rate);
  }
  advance(stop, gapRate);
  if (tail > 0) advance(rec.duration, (rec.duration - stop) / tail);
  return fromKnots(knots, rec.duration, rec.touches.filter((t) => t.t < stop));
};
