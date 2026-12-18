import { Studio } from './Studio';
import { alignTime, recording } from './scenes';
import { appName, brandLayout, captions, useLang } from './i18n';
import type { ThemeName } from './theme';
import { CameraMotionBlur } from '@remotion/motion-blur';
import { loadFont } from '@remotion/google-fonts/InterTight';
import {
  AbsoluteFill,
  Easing,
  interpolate,
  OffthreadVideo,
  Sequence,
  staticFile,
  useCurrentFrame,
  useVideoConfig,
} from 'remotion';
import { Device, glass } from './components/Device';
import { Stitch, lime } from './components/Logo';
import { palette } from './theme';

export const tight = loadFont('normal', { weights: ['600'], subsets: ['latin', 'cyrillic'] }).fontFamily;
const ease = Easing.bezier(0.65, 0, 0.35, 1);
const clamp = { extrapolateLeft: 'clamp', extrapolateRight: 'clamp' } as const;
export const move = (f: number, start: number, end: number) =>
  interpolate(f, [start, end], [0, 1], { ...clamp, easing: ease });
export const mix = (from: number, to: number, p: number) => from + (to - from) * p;

// Scene changes are one vertical page scroll: the old phone leaves upwards and the
// next one rises from below at the same speed, with camera motion blur.
/** Horizontal centre of the phone in every Main shot; scenes move only vertically. */
export const PHONE_X = 960;
export const SCROLL = 1130;
export const SCROLL_LENGTH = 48;
export const scrolled = (f: number, start: number) => move(f, start, start + SCROLL_LENGTH);
export const inScroll = (f: number, starts: number[]) =>
  starts.some((start) => f >= start - 2 && f < start + SCROLL_LENGTH + 2);
export const ScrollBlur = ({ children }: { children: React.ReactNode }) => (
  <CameraMotionBlur samples={8} shutterAngle={150}>
    {children}
  </CameraMotionBlur>
);

/** The brand mark: forest on the light intro, lime on the dark finale. */
export function Brand({
  size,
  appear = 1,
  draw = 1,
  night = false,
}: {
  size: number;
  appear?: number;
  draw?: number;
  night?: boolean;
}) {
  return (
    <div style={{ opacity: appear, transform: 'scale(' + (0.92 + 0.08 * appear) + ')' }}>
      <Stitch size={size} draw={draw} color={night ? lime : palette.forest} />
    </div>
  );
}

export function Words({
  lines,
  at,
  until,
  x,
  y,
  brand = false,
  night = false,
  poster = false,
}: {
  lines: string[];
  at: number;
  until: number;
  x: number;
  y: number;
  brand?: boolean;
  night?: boolean;
  poster?: boolean;
}) {
  const frame = useCurrentFrame();
  if (!poster && (frame < at || frame >= until)) return null;
  let index = 0;
  return (
    <div
      style={{
        position: 'absolute',
        left: x,
        top: y,
        transform: 'translate(-50%,-50%)',
        opacity: poster ? 1 : 1 - move(frame, until - 15, until),
        fontFamily: tight,
        fontSize: brand ? 79 : 62,
        fontWeight: 600,
        letterSpacing: '-.02em',
        lineHeight: 1.04,
        color: night ? '#F5F1E8' : palette.ink,
      }}
    >
      {lines.map((line) => (
        <div key={line} style={{ whiteSpace: 'nowrap' }}>
          {line.split(' ').map((word, i) => {
            const start = at + index++ * 4;
            const p = poster ? 1 : move(frame, start, start + 36);
            return (
              <span
                key={i}
                style={{
                  display: 'inline-block',
                  marginLeft: i ? '.21em' : 0,
                  opacity: p,
                  transform: 'translateY(' + 24 * (1 - p) + 'px)',
                  filter: p < 1 ? 'blur(' + 8 * (1 - p) + 'px)' : 'none',
                }}
              >
                {word}
              </span>
            );
          })}
        </div>
      ))}
    </div>
  );
}

const TO_EXPENSE = 300;
const TO_INBOX = 700;
const FLY = TO_EXPENSE + SCROLL_LENGTH;
const today = (f: number) => <Plate id="today" time={Math.min(f / 60, 4.4)} ru />;
const expenseTime = (f: number) =>
  interpolate(
    f,
    [TO_EXPENSE, FLY, FLY + 54, FLY + 64, 516, 538, 595, 643, 690, 727],
    [2.8, 2.9, 3.0, 4.28, 7.88, 8.48, 9.24, 10.22, 11.31, 12.8],
    clamp,
  );
const inboxTime = (f: number) =>
  interpolate(
    f,
    [727, 766, 856, 899, 941, 982, 1036, 1079],
    [1.84, 2, 2.31, 2.58, 3.55, 4.91, 5.92, 7.13],
    clamp,
  );
/** `ru`: the time is written against the Russian recording and is moved to the same moment of this language's one. */
export function Plate({ id, time, theme = 'light', ru = false }: { id: string; time: number; theme?: ThemeName; ru?: boolean }) {
  const frame = useCurrentFrame();
  const { fps } = useVideoConfig();
  const lang = useLang();
  const rec = recording(id, theme, lang);
  if (ru) time = alignTime(id, theme, lang, time);
  if (!rec.file)
    return (
      <AbsoluteFill
        style={{
          background: theme === 'light' ? palette.paper : '#282828',
          color: 'grey',
          alignItems: 'center',
          justifyContent: 'center',
          fontSize: 32,
        }}
      >
        Макет · {id}
      </AbsoluteFill>
    );
  return (
    <Sequence from={frame - Math.round(time * 60)} layout="none">
      <OffthreadVideo
        muted
        playbackRate={fps / 60}
        src={staticFile(rec.file)}
        style={{ display: 'block', width: glass.w, height: glass.h }}
      />
    </Sequence>
  );
}

type Crop = { x: number; y: number; w: number; h: number; r: number };
export const budget = { x: 33, y: 183, w: 537, h: 524, r: 43 };
export const payment = { x: 27, y: 225, w: 549, h: 192, r: 32 };
const confirm = { x: 512, y: 116, w: 68, h: 68, r: 35 };
const review = { x: 47, y: 324, w: 179, h: 74, r: 37 };

export function Detail({
  crop,
  lift = 0,
  press = 0,
  source,
}: {
  crop: Crop;
  lift?: number;
  press?: number;
  source: React.ReactNode;
}) {
  if (lift <= 0 && press <= 0) return null;
  const { x, y, w, h, r } = crop;
  return (
    <div
      style={{
        position: 'absolute',
        left: x,
        top: y,
        width: w,
        height: h,
        borderRadius: r,
        overflow: 'hidden',
        transform: 'perspective(1600px) translateZ(' + lift * 215 + 'px) scale(' + (1 + 0.125 * lift - 0.03 * press) + ')',
        boxShadow: '0 ' + lift * 29 + 'px ' + lift * 52 + 'px rgba(18,28,21,' + lift * 0.23 + ')',
      }}
    >
      <div style={{ position: 'absolute', left: -x, top: -y }}>{source}</div>
    </div>
  );
}

function ShotPhone({
  x,
  y,
  scale,
  children,
  detail,
}: {
  x: number;
  y: number;
  scale: number;
  children: React.ReactNode;
  detail?: React.ReactNode;
}) {
  return (
    <div
      style={{
        position: 'absolute',
        left: x - glass.w / 2,
        top: y - glass.h / 2,
        width: glass.w,
        height: glass.h,
        transform: 'scale(' + scale + ')',
      }}
    >
      <Device yaw={0}>{children}</Device>
      {detail}
    </div>
  );
}

function blocking(f: number) {
  const intro = move(f, -14, 88);
  const toExpense = scrolled(f, TO_EXPENSE);
  const toInbox = scrolled(f, TO_INBOX);
  const fly = move(f, FLY, FLY + 54);
  const retreat = move(f, 532, 586);
  const macro = fly - retreat;
  const todayX = PHONE_X;
  const expenseX = PHONE_X;
  const inboxX = PHONE_X;
  const light = f < TO_INBOX ? mix(todayX, expenseX, toExpense) : mix(expenseX, inboxX, toInbox);
  const scrolling = Math.sin(Math.PI * toExpense) + Math.sin(Math.PI * toInbox);
  return { intro, toExpense, toInbox, fly, retreat, macro, todayX, expenseX, inboxX, light, scrolling };
}

function Shot({ poster = false }: { poster?: boolean }) {
  const frame = useCurrentFrame();
  const f = poster ? 156 : frame;
  const { intro, toExpense, toInbox, macro, todayX, expenseX, inboxX } = blocking(f);
  const press = (start: number) => Math.sin(Math.PI * interpolate(f, [start, start + 7], [0, 1], clamp));
  const lift = move(f, 190, 244) - move(f, 250, 298);
  const raised = move(f, 759, 808) - move(f, 845, 894);
  const lifted = (amount: number, source: React.ReactNode) => (
    <AbsoluteFill style={{ filter: amount > 0 ? 'blur(' + 1.45 * amount + 'px)' : 'none' }}>{source}</AbsoluteFill>
  );

  const todayScale = 0.666 + 0.021 * move(f, 100, TO_EXPENSE);
  const expenseScale = mix(0.687 + 0.012 * move(f, 590, 698), 3.27, macro);
  // On the close-up the amount and the first row of categories span the canvas.
  const focusY = mix(359, 380, move(f, 417, 530));
  const blur =
    macro > 0 && f > FLY + 53 && f < 534 ? (move(f, FLY + 54, FLY + 79) - move(f, 495, 534)) * 2.4 : 0;
  const todaySource = today(f);
  const expenseSource = <Plate id="expense" time={expenseTime(f)} ru />;
  const inboxSource = <Plate id="inbox" time={inboxTime(f)} ru />;
  return (
    <AbsoluteFill>
      {f < FLY && (
        <ShotPhone
          x={todayX}
          y={540 + 980 * (1 - intro) - SCROLL * toExpense}
          scale={todayScale}
          detail={<Detail crop={budget} lift={lift} source={todaySource} />}
        >
          {lifted(lift, todaySource)}
        </ShotPhone>
      )}
      {f >= TO_EXPENSE && f < TO_INBOX + SCROLL_LENGTH && (
        <ShotPhone
          x={expenseX}
          y={540 + SCROLL * (1 - toExpense) - SCROLL * toInbox + (glass.h / 2 - focusY) * expenseScale * macro}
          scale={expenseScale}
        >
          {expenseSource}
          {blur > 0 && (
            <AbsoluteFill style={{ clipPath: 'inset(359px 0 0 0)' }}>
              <AbsoluteFill style={{ filter: 'blur(' + blur + 'px)' }}>{expenseSource}</AbsoluteFill>
            </AbsoluteFill>
          )}
          <Detail crop={confirm} press={press(639)} source={expenseSource} />
        </ShotPhone>
      )}
      {f >= TO_INBOX && (
        <ShotPhone
          x={inboxX}
          y={540 + SCROLL * (1 - toInbox)}
          scale={0.665 + 0.02 * move(f, TO_INBOX + SCROLL_LENGTH, 1079)}
          detail={<Detail crop={payment} lift={raised} source={inboxSource} />}
        >
          {lifted(raised, inboxSource)}
          <Detail crop={review} press={press(893)} source={inboxSource} />
        </ShotPhone>
      )}
    </AbsoluteFill>
  );
}

export const StyleTest = ({ poster = false }: { poster?: boolean }) => {
  const frame = useCurrentFrame();
  const lang = useLang();
  const text = captions[lang];
  const f = poster ? 156 : frame;
  const { light, scrolling } = blocking(f);
  const scroll = !poster && inScroll(f, [TO_EXPENSE, TO_INBOX]);
  const fast =
    !poster &&
    [
      [10, 86],
      [FLY + 2, FLY + 48],
      [536, 582],
    ].some(([start, end]) => f >= start && f < end);
  const shot = <Shot poster={poster} />;
  return (
    <AbsoluteFill>
      <Studio
        x={light}
        opacity={(move(f, 24, 88) - move(f, FLY, FLY + 44) + move(f, 540, 586)) * (1 - scrolling)}
      />
      {scroll ? (
        <ScrollBlur>{shot}</ScrollBlur>
      ) : fast ? (
        <CameraMotionBlur samples={6} shutterAngle={180}>
          {shot}
        </CameraMotionBlur>
      ) : (
        shot
      )}
      {f < 198 && (
        <div style={{ position: 'absolute', left: brandLayout[lang].intro, top: 484, transform: 'translate(-50%,-50%)', opacity: 1 - move(f, 183, 198) }}>
          <Brand size={180} appear={poster ? 1 : move(f, 80, 112)} draw={poster ? 1 : move(f, 92, 136)} />
        </div>
      )}
      <Words lines={[appName[lang]]} at={96} until={198} poster={poster} x={brandLayout[lang].intro} y={645} brand />
      <Words lines={text.intro} at={102} until={198} poster={poster} x={1550} y={540} />
      <Words lines={text.scenes[0]} at={206} until={306} x={1530} y={540} />
      <Words lines={text.scenes[1]} at={576} until={698} x={470} y={540} />
      <Words lines={text.scenes[2]} at={761} until={884} x={1470} y={540} />
    </AbsoluteFill>
  );
};
