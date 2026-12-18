import { CameraMotionBlur } from '@remotion/motion-blur';
import { AbsoluteFill, useCurrentFrame } from 'remotion';
import {
  StyleTest,
  Words,
  Plate,
  Detail,
  budget,
  payment,
  move,
  mix,
  SCROLL,
  SCROLL_LENGTH,
  scrolled,
  inScroll,
  ScrollBlur,
  PHONE_X,
  Brand,
  tight,
} from './StyleTest';
import { Device, glass } from './components/Device';
import { Studio } from './Studio';
import { buildEdit, buildFormEdit } from './edit';
import { alignTime, recording, scenes } from './scenes';
import { LangContext, appName, brandLayout, captions, useLang, type Lang } from './i18n';
import { type ThemeName } from './theme';

function Phone({
  x,
  y = 540,
  scale = 0.68,
  children,
  detail,
}: {
  x: number;
  y?: number;
  scale?: number;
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
        transform: `scale(${scale})`,
      }}
    >
      <Device yaw={0}>{children}</Device>
      {detail}
    </div>
  );
}

type SceneProps = {
  index: number;
  theme: ThemeName;
  frame: number;
  length: number;
  x: number;
  second?: number;
  scale?: number;
  y?: number;
  loop?: boolean;
  poster?: boolean;
};
function Scene({ index, theme, frame, length, x, second, scale, y, loop, poster }: SceneProps) {
  const { id } = scenes[index];
  const lang = useLang();
  const pair = id === 'lists';
  const a = recording(pair ? 'lists-a' : id, theme, lang);
  const b = recording('lists-b', theme, lang);
  const t = Math.max(0, frame / 60);
  const target = length - (loop ? 0.8 : 0);
  // The reminder form plays near real speed; see buildFormEdit.
  const edit =
    id === 'reminder'
      ? buildFormEdit(a, target, alignTime('reminder', theme, lang, 6))
      : buildEdit(pair ? { ...a, duration: Math.max(a.duration, b.duration), events: b.events } : a, target);
  const reset = loop ? move(t, length - 0.75, length - 0.1) : 0;
  const taps = edit.touches.filter((tap) => tap.kind === 'tap');
  const night = theme === 'evening';
  const stroke = night ? '#282828' : '#1F3B31';
  const fill = night ? '#FABD2F' : '#DCEB9D';
  const push = a.events?.find((e) => e.kind === 'push');
  const banner = push ? move(t, edit.out(push.t), edit.out(push.t) + 0.68) * (1 - reset) : 0;
  const lift =
    loop && index === 0
      ? move(t, 0.6, 1.5) - move(t, 2.4, 3.3)
      : loop && index === 2 && taps.length > 1
        ? move(t, taps[0].t + 0.36, taps[0].t + 0.78) - move(t, taps[1].t - 0.4, taps[1].t)
        : 0;
  return (
    <>
      {(pair ? ['lists-a', 'lists-b'] : [id]).map((name, i) => {
        const time = reset === 1 ? 0 : edit.src(t);
        const source = <Plate id={name} theme={theme} time={time} />;
        return (
          <Phone
            key={name}
            x={i ? second! : x}
            scale={scale}
            y={y}
            detail={
              lift > 0 ? <Detail lift={lift} source={source} crop={index === 0 ? budget : payment} /> : null
            }
          >
            <AbsoluteFill
              style={{
                transformOrigin: '50% 4%',
                transform: `scale(${1 + 0.068 * banner})`,
                filter: lift > 0 ? `blur(${1.45 * lift}px)` : 'none',
              }}
            >
              {source}
              {reset > 0 && reset < 1 && (
                <AbsoluteFill style={{ opacity: reset }}>
                  <Plate id={name} time={0} theme={theme} />
                </AbsoluteFill>
              )}
              {i === 1 &&
                !poster &&
                b.events
                  ?.filter((e) => e.kind === 'remote')
                  .map((e, j) => {
                    const age = t - edit.out(e.t) + 0.12;
                    if (age < 0 || age > 0.4 || !taps[j]) return null;
                    return (
                      <div
                        key={j}
                        style={{
                          position: 'absolute',
                          left: '4%',
                          width: '92%',
                          height: 78,
                          top: taps[j].y * glass.h - 39,
                          borderRadius: 28,
                          border: '5px solid ' + (night ? fill : stroke),
                          opacity: Math.sin((Math.PI * age) / 0.4),
                        }}
                      />
                    );
                  })}
              {loop &&
                !i &&
                !poster &&
                edit.touches.map((tap, j) => {
                  const age = t - tap.t;
                  if (tap.kind === 'type' || age < -0.09 || age > tap.duration + 0.24) return null;
                  const p = move(age, 0, Math.max(0.01, tap.duration));
                  return (
                    <div
                      key={j}
                      style={{
                        position: 'absolute',
                        width: 53,
                        height: 53,
                        boxSizing: 'border-box',
                        borderRadius: '50%',
                        background: fill,
                        border: '3px solid ' + stroke,
                        left: mix(tap.x, tap.toX, p) * glass.w - 26.5,
                        top: mix(tap.y, tap.toY, p) * glass.h - 26.5,
                        opacity: 0.5 * (move(age, -0.09, 0) - move(age, tap.duration, tap.duration + 0.24)),
                      }}
                    />
                  );
                })}
            </AbsoluteFill>
          </Phone>
        );
      })}
    </>
  );
}

type LoopProps = { index: number; theme: ThemeName; caption?: boolean; poster?: boolean; lang?: Lang };
export function Loop({ lang = 'ru', ...props }: LoopProps) {
  return (
    <LangContext.Provider value={lang}>
      <LoopShot {...props} />
    </LangContext.Provider>
  );
}

function LoopShot({ index, theme, caption = true, poster = false }: LoopProps) {
  const frame = useCurrentFrame();
  const { loop } = scenes[index];
  const lines = captions[useLang()].scenes[index];
  const f = poster ? [110, 245, 80, 210, 564, 270, 120][index] : frame;
  const night = theme === 'evening';
  const pair = index === 5;
  const widgets = index === 6;
  const center = caption ? (pair ? 1070 : 1000) : 960;
  const feet = pair ? [center - 246, center + 246] : [center];
  // A slow, closed scale path keeps speed and position continuous at the loop boundary.
  const drift = (1 - Math.cos((2 * Math.PI * f) / (loop * 60 - 1))) / 2;
  return (
    <AbsoluteFill>
      <Studio x={center} night={+night} feet={feet} opacity={widgets ? 0 : 1} />
      <Scene
        index={index}
        theme={theme}
        frame={f}
        length={loop}
        x={feet[0]}
        second={feet[1]}
        scale={widgets ? 1.32 : 0.666 + 0.021 * drift}
        y={widgets ? 989 - 12 * drift : 540}
        loop
        poster={poster}
      />
      {caption && (
        <Words
          lines={lines}
          at={12}
          until={138}
          night={night}
          poster={poster}
          x={pair ? 300 : widgets ? 327 : 430}
          y={540}
        />
      )}
    </AbsoluteFill>
  );
}

// Scene changes in Main: each one is the same upward scroll (see ScrollBlur).
const SCROLLS = [1080, 1413, 1653, 2256, 2676, 3006];
function blocking(f: number) {
  const progress = SCROLLS.map((start) => scrolled(f, start));
  const [, , , , widgets, end] = progress;
  const night = move(f, 1500, 1590);
  const close = move(f, 2793, 2847);
  // Every phone (and the middle of the lists pair) stands on the same vertical axis.
  const reportX = PHONE_X;
  const calendarX = PHONE_X;
  const left = PHONE_X - 246;
  const right = PHONE_X + 246;
  const widgetX = PHONE_X;
  const finalX = PHONE_X;
  // Resting layout of each shot: inbox, reports, day/evening, calendar, lists, widgets, final.
  const shots = [[PHONE_X], [reportX], [PHONE_X], [calendarX], [left, right], [widgetX], [finalX]];
  // Vertical centre of shot k: it rises with scroll k-1 and leaves with scroll k.
  const slot = (k: number) =>
    540 + SCROLL * (1 - (k ? progress[k - 1] : 1)) - SCROLL * (k < progress.length ? progress[k] : 0);
  let j = progress.findIndex((p) => p < 1);
  if (j < 0) j = progress.length;
  const p = j < progress.length ? progress[j] : 0;
  const centre = (xs: number[]) => xs.reduce((a, b) => a + b) / xs.length;
  const light = j < progress.length ? mix(centre(shots[j]), centre(shots[j + 1]), p) : centre(shots[j]);
  const feet = p < 0.5 ? shots[j] : shots[j + 1];
  // Floor shadows fade out while phones are in the air.
  const shadow = 1 - Math.sin(Math.PI * p);
  return { feet, light, night, shadow, widgets, end, close, slot, reportX, calendarX, left, right, widgetX, finalX };
}

function Action() {
  const f = useCurrentFrame();
  const { night, close, slot, reportX, calendarX, left, right, widgetX, finalX } = blocking(f);
  const [sweep, dusk, calendar, lists, widgets, end] = SCROLLS;
  const day = <Plate id="today" time={1.5} ru />;
  const evening = <Plate id="today" theme="evening" time={1.5} ru />;
  const edge = night * 120 - 10;
  const zoom = close - move(f, 2952, 3006);
  const scale = mix(0.68, 3.42, zoom);
  return (
    <AbsoluteFill>
      {f < sweep + SCROLL_LENGTH && (
        <Phone x={PHONE_X} y={slot(0)} scale={0.685}>
          <Plate id="inbox" time={7.13} ru />
        </Phone>
      )}
      {f >= sweep && f < dusk + SCROLL_LENGTH && (
        <Scene index={3} frame={f - 1134} length={5} theme="light" x={reportX} y={slot(1)} />
      )}
      {f >= dusk && f < calendar + SCROLL_LENGTH && (
        <Phone x={PHONE_X} y={slot(2)}>
          {night < 1 && day}
          {night > 0 && (
            <AbsoluteFill
              style={{ maskImage: `linear-gradient(black ${edge - 10}%,transparent ${edge + 10}%)` }}
            >
              {evening}
            </AbsoluteFill>
          )}
        </Phone>
      )}
      {f >= calendar && f < lists + SCROLL_LENGTH && (
        <Scene index={4} frame={f - 1680} length={9.7} theme="evening" x={calendarX} y={slot(3)} />
      )}
      {f >= lists && f < widgets + SCROLL_LENGTH && (
        <Scene index={5} frame={f - 2283} length={7} theme="evening" x={left} second={right} y={slot(4)} />
      )}
      {f >= widgets && f < end + SCROLL_LENGTH && (
        <Phone x={widgetX} scale={scale} y={slot(5) + (glass.h / 2 - 551) * scale * zoom}>
          <Plate id="widgets" theme="evening" time={Math.min(3.9, Math.max(0, (f - 2730) / 60))} ru />
        </Phone>
      )}
      {f >= end && (
        <Phone x={finalX} y={slot(6)}>
          {evening}
        </Phone>
      )}
    </AbsoluteFill>
  );
}

export function Main({ link = '', lang = 'ru' }: { link?: string; lang?: Lang }) {
  return (
    <LangContext.Provider value={lang}>
      <MainShot link={link} />
    </LangContext.Provider>
  );
}

function MainShot({ link }: { link: string }) {
  const f = useCurrentFrame();
  const lang = useLang();
  const text = captions[lang];
  if (f < 1080) return <StyleTest />;
  const { feet, light, night, close, shadow } = blocking(f);
  const scroll = inScroll(f, SCROLLS);
  const fast = [2820, 2979].some((at) => Math.abs(f - at) < 24);
  return (
    <AbsoluteFill>
      <Studio x={light} night={night} feet={feet} opacity={(1 - close + move(f, 2952, 3006)) * shadow} />
      {scroll ? (
        <ScrollBlur>
          <Action />
        </ScrollBlur>
      ) : fast ? (
        <CameraMotionBlur samples={6} shutterAngle={180}>
          <Action />
        </CameraMotionBlur>
      ) : (
        <Action />
      )}
      <Words lines={text.scenes[3]} at={1140} until={1264} x={421} y={540} />
      <Words lines={text.dayEvening} at={1545} until={1653} night x={1480} y={540} />
      <Words lines={text.scenes[4]} at={1710} until={1834} night x={1470} y={540} />
      <Words lines={text.scenes[5]} at={2313} until={2437} night x={295} y={540} />
      <Words lines={text.scenes[6]} at={2730} until={2813} night x={405} y={540} />
      {f >= 3060 && (
        <div
          style={{
            position: 'absolute',
            left: brandLayout[lang].outro,
            top: 560,
            transform: 'translate(-50%,-50%)',
            opacity: move(f, 3060, 3114),
            color: '#F5F1E8',
            fontFamily: tight,
            textAlign: 'center',
          }}
        >
          <div style={{ display: 'flex', flexDirection: 'column', gap: 34, alignItems: 'center' }}>
            <Brand size={190} night draw={move(f, 3072, 3132)} />
            <div style={{ fontSize: brandLayout[lang].size, fontWeight: 600, letterSpacing: '-.02em', lineHeight: 1 }}>{appName[lang]}</div>
          </div>
          {link && <div style={{ fontSize: 34, marginTop: 18 }}>{link}</div>}
        </div>
      )}
    </AbsoluteFill>
  );
}
