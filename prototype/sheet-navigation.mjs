/** Keep the end of the last stroke near the start, with some preceding ink visible. */
export function automaticScrollTarget(strokeX, scrollX, viewportWidth) {
  if (![strokeX, scrollX, viewportWidth].every(Number.isFinite) || strokeX < 0 || scrollX < 0 || viewportWidth <= 0) return null;
  const visibleX = strokeX - scrollX;
  if (visibleX < viewportWidth * 0.8) return null;
  return scrollX + Math.min(viewportWidth * 0.8, Math.max(0, visibleX - viewportWidth * 0.2));
}
