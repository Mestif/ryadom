import React from 'react';

// Half-resolution simulator coordinates. The glass, rails and buttons rotate
// about the same physical centre as the screen.
export const glass = { w: 603, h: 1311, r: 86 };
const rail =
  'linear-gradient(180deg,#565651,#f7f5eb 4%,#a7a49a 10%,#76746e 28%,#dfdbce 58%,#99968e 89%,#fcf9ef 97%,#54534e)';
const titanium =
  'linear-gradient(126deg,#646159 0%,#e0dbd0 8%,#8d8a82 17%,#fdfbf4 32%,#8b887f 48%,#dbd6ca 59%,#69675f 82%,#f9f5eb 96%,#96928a)';
export const Device = ({ yaw, children }: { yaw: number; children: React.ReactNode }) => {
  const w = glass.w + 36,
    h = glass.h + 36;
  const shell: React.CSSProperties = { position: 'absolute', inset: -18, borderRadius: glass.r + 18 };
  const side = Math.sin((yaw * Math.PI) / 180) * -48;
  return (
    <>
      <div
        style={{
          ...shell,
          transform: 'translateX(' + side + 'px)',
          background: rail,
          boxShadow: '0 54px 84px -30px rgba(39,30,17,.19),0 13px 20px -10px rgba(28,22,18,.17)',
        }}
      />
      <div
        style={{
          ...shell,
          background: titanium,
          boxShadow: 'inset 0 0 0 1.5px #5a5852, inset 0 0 0 3px #ffffff94',
        }}
      >
        {[-1, 1].map((s) => (
          <div
            key={s}
            style={{
              position: 'absolute',
              left: s < 0 ? 1 : w - 6,
              top: 98,
              height: h - 196,
              width: 5,
              background: rail,
              borderRadius: 4,
            }}
          />
        ))}
        {[
          [0, 237, 50],
          [0, 326, 95],
          [0, 443, 95],
          [1, 365, 145],
          [1, 955, 113],
        ].map(([right, top, height]) => (
          <div
            key={top}
            style={{
              position: 'absolute',
              top,
              left: right ? w - 1 : -5,
              width: 6,
              height,
              borderRadius: 4,
              background: rail,
              boxShadow: 'inset 0 0 0 1px #615e57',
            }}
          />
        ))}
        <div
          style={{
            position: 'absolute',
            inset: 6,
            borderRadius: glass.r + 12,
            background: '#080809',
            boxShadow: '0 0 0 1.4px #343432,inset 0 0 0 2px #202020',
          }}
        />
        <div
          style={{
            position: 'absolute',
            top: 7,
            left: w / 2 - 62,
            width: 124,
            height: 4,
            background: '#30302d',
            borderRadius: 3,
          }}
        />
      </div>
      <div
        style={{
          position: 'absolute',
          inset: 0,
          borderRadius: glass.r,
          overflow: 'hidden',
          background: '#080808',
        }}
      >
        {children}
      </div>
    </>
  );
};
