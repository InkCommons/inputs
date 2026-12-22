const assert = require('node:assert/strict');
const fs = require('node:fs');
const { pathToFileURL } = require('node:url');
const path = require('node:path');
(async () => {
  const wasmPath = process.argv[2];
  assert.ok(wasmPath, 'pass the pinned formula_web.wasm path');
  const { instance } = await WebAssembly.instantiate(fs.readFileSync(wasmPath), {});
  const { generateFormulaInk } = await import(pathToFileURL(path.resolve(__dirname, '../desktop/macos/MathEditor/synthetic-formula.mjs')));
  for (const latex of ['x^2+1', '\\frac{3}{\\sqrt{1-x}}']) {
    const strokes = generateFormulaInk(instance.exports, latex);
    assert.ok(strokes.length >= 3);
    assert.ok(strokes.every(stroke => stroke.length && stroke.every(p => Object.values(p).every(Number.isFinite))));
  }
  assert.throws(() => generateFormulaInk(instance.exports, '\\thiscommanddoesnotexist{x}'), /cannot yet be drawn/);
  assert.throws(() => generateFormulaInk(instance.exports, ''), /empty/);
  const textPath = process.argv[3];
  if (textPath) {
    const textApi = (await WebAssembly.instantiate(fs.readFileSync(textPath), {})).instance.exports;
    const { generateTextInk } = await import(pathToFileURL(path.resolve(__dirname, '../desktop/macos/MathEditor/synthetic-formula.mjs')));
    assert.ok(generateTextInk(textApi, 'bonjour').length > 0);
    assert.throws(() => generateTextInk(textApi, 'a'.repeat(513)), /too long/);
  }
  console.log('Synthetic formulas return finite, separate strokes; unsupported formulas are rejected');
})().catch(error => { console.error(error); process.exitCode = 1; });
