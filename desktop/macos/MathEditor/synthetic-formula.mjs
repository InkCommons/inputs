// Adapters for the pinned InkCommons Cursive WebAssembly bridges. Input stays
// in this process and all returned points are copied from WebAssembly memory.
function copyStrokes(api, count, downOffset) {
  if (count < 0) throw new Error('This input cannot yet be drawn as handwriting.');
  if (!count || count > 100000) throw new Error('Handwriting is empty or too large.');
  const points = new Float64Array(api.memory.buffer, api.points(), count * 6);
  const strokes = [];
  let stroke = null;
  for (let i = 0; i < count; i++) {
    const offset = i * 6;
    const x = points[offset], y = points[offset + 1], pressure = points[offset + 2], t = points[offset + 3], down = points[offset + downOffset];
    if (![x, y, pressure, t, down].every(Number.isFinite) || pressure < 0 || pressure > 1 || t < 0) throw new Error('Handwriting contains an invalid point.');
    if (down === 0) { stroke = []; strokes.push(stroke); }
    if (!stroke) throw new Error('Handwriting does not begin with a new stroke.');
    stroke.push({x, y, pressure, t});
  }
  return strokes;
}
export function generateFormulaInk(api, latex) {
  if (typeof latex !== 'string' || !latex.trim()) throw new Error('Formula is empty.');
  const encoded = new TextEncoder().encode(latex);
  if (encoded.length > api.input_size()) throw new Error('Formula is too long to draw.');
  new Uint8Array(api.memory.buffer, api.input(), encoded.length).set(encoded);
  return copyStrokes(api, api.layout(encoded.length, 7n, 0, 0), 5);
}
export function generateTextInk(api, text) {
  if (typeof text !== 'string' || !text.trim()) throw new Error('Text is empty.');
  const encoded = new TextEncoder().encode(text);
  // The upstream writing_systems bridge has a fixed 512-byte input buffer.
  if (encoded.length > 512) throw new Error('Text is too long to draw; paste a shorter passage.');
  new Uint8Array(api.memory.buffer, api.input(), encoded.length).set(encoded);
  return copyStrokes(api, api.generate(encoded.length, 0), 4);
}
