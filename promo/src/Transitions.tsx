import { CameraMotionBlur } from '@remotion/motion-blur';
import { AbsoluteFill, useCurrentFrame } from 'remotion';
import { Device, glass } from './components/Device';
import { Studio } from './Studio';
import { Plate, Words, move, mix } from './StyleTest';

/**
 * Transition samples without a 3D phone turn: «Сегодня» → «Расход в три шага».
 * A — shared element morph, B — vertical scroll, C — focus pull, D — light band.
 * Not used by Main or Loop yet.
 */
export type TransitionVariant = 'A' | 'B' | 'C' | 'D';

export const SAMPLE_FRAMES = 270;
const START = 120;
const LENGTH = 48; // 0.8 s at 60 fps
const END = START + LENGTH;
const PHONE_X = 1210;
const SCALE = 0.68;
const CAPTION_X = 560;

const today = (f: number) => <Plate id="today" time={Math.min(4.4, 1.5 + f / 60)} />;
const expense = (f: number) => <Plate id="expense" time={2.6 + Math.max(0, f - END) / 60} />;

function Phone({ y = 540, children }: { y?: number; children: React.ReactNode }) {
  return (
    <div
      style={{
        position: 'absolute',
        left: PHONE_X - glass.w / 2,
        top: y - glass.h / 2,
        width: glass.w,
        height: glass.h,
        transform: `scale(${SCALE})`,
      }}
    >
      <Device yaw={0}>{children}</Device>
    </div>
  );
}

// A. The «Расход» button grows into the expense sheet; the rest of the screen dissolves in 250 ms.
const button = { x: 59, y: 608, w: 236, h: 73, r: 37 };
const sheet = { x: 0, y: 0, w: glass.w, h: glass.h, r: glass.r };
function Morph({ f }: { f: number }) {
  const p = move(f, START, END);
  const fade = move(f, START, START + 15);
  const box = {
    x: mix(button.x, sheet.x, p),
    y: mix(button.y, sheet.y, p),
    w: mix(button.w, sheet.w, p),
    h: mix(button.h, sheet.h, p),
    r: mix(button.r, sheet.r, p),
  };
  const cover = Math.max(box.w / glass.w, box.h / glass.h);
  const label = 1 - move(f, START, START + 16);
  const content = move(f, START + 6, START + 30);
  if (f < START) return today(f);
  if (f >= END) return expense(f);
  return (
    <AbsoluteFill style={{ background: '#EAE6DD' }}>
      <AbsoluteFill style={{ opacity: 1 - fade }}>{today(f)}</AbsoluteFill>
      <div
        style={{
          position: 'absolute',
          left: box.x,
          top: box.y,
          width: box.w,
          height: box.h,
          borderRadius: box.r,
          overflow: 'hidden',
          background: '#1F3B31',
          boxShadow: `0 ${18 * (1 - p)}px ${40 * (1 - p)}px rgba(18,28,21,${0.18 * Math.sin(Math.PI * p)})`,
        }}
      >
        <div
          style={{
            position: 'absolute',
            left: (box.w - glass.w * cover) / 2,
            top: (box.h - glass.h * cover) / 2,
            width: glass.w,
            height: glass.h,
            transformOrigin: '0 0',
            transform: `scale(${cover})`,
            opacity: content,
          }}
        >
          {expense(f)}
        </div>
        {label > 0 && (
          <div
            style={{
              position: 'absolute',
              left: (box.w - button.w) / 2,
              top: (box.h - button.h) / 2,
              width: button.w,
              height: button.h,
              overflow: 'hidden',
              borderRadius: button.r,
              opacity: label,
            }}
          >
            <div style={{ position: 'absolute', left: -button.x, top: -button.y }}>{today(f)}</div>
          </div>
        )}
      </div>
    </AbsoluteFill>
  );
}

// D. A soft diagonal band of studio light crosses the glass and leaves the new screen behind it.
function Band({ f }: { f: number }) {
  if (f < START) return today(f);
  if (f >= END) return expense(f);
  const e = mix(-18, 118, move(f, START, END));
  const light = 'rgba(255,251,240,';
  return (
    <AbsoluteFill>
      {today(f)}
      <AbsoluteFill
        style={{
          maskImage: `linear-gradient(150deg, black ${e - 4}%, transparent ${e + 4}%)`,
        }}
      >
        {expense(f)}
      </AbsoluteFill>
      <AbsoluteFill
        style={{
          background: `linear-gradient(150deg, ${light}0) ${e - 16}%, ${light}.34) ${e - 3}%, ${light}.34) ${e + 1}%, ${light}0) ${e + 12}%)`,
        }}
      />
    </AbsoluteFill>
  );
}

function Stage({ variant, f }: { variant: TransitionVariant; f: number }) {
  if (variant === 'B') {
    // One continuous page scroll: both phones share the same offset.
    const shift = 1130 * move(f, START, END);
    const fast = f > START - 2 && f < END + 2;
    const phones = (
      <AbsoluteFill>
        {f < END && <Phone y={540 - shift}>{today(f)}</Phone>}
        {f >= START && <Phone y={540 + 1130 - shift}>{expense(f)}</Phone>}
      </AbsoluteFill>
    );
    return fast ? (
      <CameraMotionBlur samples={8} shutterAngle={150}>
        {phones}
      </CameraMotionBlur>
    ) : (
      phones
    );
  }
  if (variant === 'C') {
    const swap = move(f, START + LENGTH / 2 - 4, START + LENGTH / 2 + 4);
    return (
      <Phone>
        {today(f)}
        {swap > 0 && <AbsoluteFill style={{ opacity: swap }}>{expense(f)}</AbsoluteFill>}
      </Phone>
    );
  }
  return <Phone>{variant === 'A' ? <Morph f={f} /> : <Band f={f} />}</Phone>;
}

export function TransitionSample({ variant }: { variant: TransitionVariant }) {
  const f = useCurrentFrame();
  // C: lens defocus over background and phone, plus a slight camera push 1.00 → 1.03.
  const focus = variant === 'C' ? move(f, START, START + LENGTH / 2) - move(f, START + LENGTH / 2, END) : 0;
  const push = variant === 'C' ? 1 + 0.03 * move(f, START - 30, END + 30) : 1;
  return (
    <AbsoluteFill>
      <AbsoluteFill
        style={{
          transform: `scale(${push})`,
          filter: focus > 0 ? `blur(${14 * focus}px)` : 'none',
        }}
      >
        <Studio
          x={PHONE_X}
          opacity={variant === 'B' ? 1 - Math.sin(Math.PI * move(f, START, END)) : 1}
        />
        <Stage variant={variant} f={f} />
      </AbsoluteFill>
      <Words lines={['Весь месяц', 'перед глазами']} at={6} until={START + 6} x={CAPTION_X} y={540} />
      <Words lines={['Расход', 'в три шага']} at={END - 6} until={SAMPLE_FRAMES + 60} x={CAPTION_X} y={540} />
    </AbsoluteFill>
  );
}
