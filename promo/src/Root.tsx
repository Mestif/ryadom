import React from 'react';
import { Composition, Still } from 'remotion';
import { StyleTest } from './StyleTest';
import { Main, Loop } from './Film';
import { TransitionSample, SAMPLE_FRAMES } from './Transitions';
import { WIDTH, HEIGHT, FPS } from './theme';
import { scenes } from './scenes';
import { LANGS, LangContext, withLang, type Lang } from './i18n';
const size = { width: WIDTH, height: HEIGHT };
const Cover = ({ lang }: { lang: Lang }) => (
  <LangContext.Provider value={lang}>
    <StyleTest poster />
  </LangContext.Provider>
);
export const RemotionRoot = () => (
  <>
    <Composition id="StyleTest" component={StyleTest} {...size} fps={FPS} durationInFrames={1080} />
    {(['A', 'B', 'C', 'D'] as const).map((variant) => (
      <Composition
        key={variant}
        id={'Transition-' + variant}
        component={TransitionSample}
        {...size}
        fps={FPS}
        durationInFrames={SAMPLE_FRAMES}
        defaultProps={{ variant }}
      />
    ))}
    {LANGS.map((lang) => (
      <React.Fragment key={lang}>
        <Composition
          id={withLang('Main', lang)}
          component={Main}
          {...size}
          fps={FPS}
          durationInFrames={3243}
          defaultProps={{ link: '', lang }}
        />
        <Still id={withLang('Cover-Main', lang)} component={Cover} {...size} defaultProps={{ lang }} />
        {scenes.slice(0, 7).flatMap(({ loop }, index) =>
          (['light', 'evening'] as const).flatMap((theme) =>
            [true, false].map((caption) => {
              const id = withLang('Loop-' + (index + 1) + '-' + theme + (caption ? '' : '-clean'), lang);
              return (
                <React.Fragment key={id}>
                  <Composition
                    id={id}
                    component={Loop}
                    {...size}
                    fps={FPS}
                    durationInFrames={loop * FPS}
                    defaultProps={{ index, caption, theme, lang }}
                  />
                  <Still
                    id={'Cover-' + id}
                    component={Loop}
                    {...size}
                    defaultProps={{ index, caption, theme, lang, poster: true }}
                  />
                </React.Fragment>
              );
            }),
          ),
        )}
      </React.Fragment>
    ))}
  </>
);
