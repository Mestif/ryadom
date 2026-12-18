import React from 'react';

// The stitch mark from Ryadom/AppIcon.icon (Assets/stitch.svg), shown without its tile.
const STITCH =
  'M37 29 L35 29 C25 29 17 38.5 17 50 C17 61.5 24 71 35 71 C45 71 48.5 59.5 50 51 C52.5 39.5 58.5 31 66.5 31 C76 31 83 39 83 50 C83 60.5 76 69 66.5 69 L63.5 69';
export const lime = '#DCEB9D';

function Glyph({ color, draw }: { color: string; draw: number }) {
  return (
    <path
      d={STITCH}
      transform="translate(50 50) scale(1.12) translate(-50 -50)"
      fill="none"
      stroke={color}
      strokeWidth={11.5}
      strokeLinecap="round"
      strokeLinejoin="round"
      pathLength={100}
      strokeDasharray={100}
      strokeDashoffset={100 * (1 - draw)}
      opacity={draw > 0 ? 1 : 0}
    />
  );
}

/** The stitch alone, without the tile. */
export function Stitch({ size, color, draw = 1 }: { size: number; color: string; draw?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 100 100" style={{ display: 'block', overflow: 'visible' }}>
      <Glyph color={color} draw={draw} />
    </svg>
  );
}
