// A circular eraser removes whole strokes, including dots and line segments.
export function eraseStrokes(strokes, x, y, radius = 12) {
  const close = (a, b) => {
    const dx = b.x - a.x, dy = b.y - a.y;
    const length = dx * dx + dy * dy;
    const t = length ? Math.max(0, Math.min(1, ((x - a.x) * dx + (y - a.y) * dy) / length)) : 0;
    return (x - a.x - t * dx) ** 2 + (y - a.y - t * dy) ** 2 <= radius ** 2;
  };
  return strokes.filter(stroke => !stroke.length || !(stroke.length === 1
    ? close(stroke[0], stroke[0])
    : stroke.slice(1).some((point, index) => close(stroke[index], point))));
}
