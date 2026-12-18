import { AbsoluteFill, interpolateColors } from 'remotion';

export function Studio({
  x,
  night = 0,
  feet = [x],
  opacity = 1,
}: {
  x: number;
  night?: number;
  feet?: number[];
  opacity?: number;
}) {
  const base = interpolateColors(night, [0, 1], ['#EFEAE0', '#1D1B19']);
  const light = interpolateColors(night, [0, 1], ['#FFFBEF', '#302E2B']);
  return (
    <AbsoluteFill style={{ background: `radial-gradient(circle 1152px at ${x}px 47%, ${light}, ${base})` }}>
      {feet.map((center, i) => (
        <div
          key={i}
          style={{
            position: 'absolute',
            top: 990,
            left: center - 326,
            width: 652,
            height: 44,
            borderRadius: '50%',
            background: interpolateColors(night, [0, 1], ['#4F331C', '#000000']),
            filter: 'blur(23px)',
            opacity: opacity * (0.3 + night * 0.3),
          }}
        />
      ))}
    </AbsoluteFill>
  );
}
