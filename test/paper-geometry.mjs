import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';

// Exercise the real WebView bridge with a stub worker; no model or ink is loaded.
const enginePath = new URL('../android/app/src/main/assets/engine.js', import.meta.url);
const rulingsPath = new URL('../android/app/src/main/assets/rulings.mjs', import.meta.url);
const sanitizerPath = new URL('../android/app/src/main/assets/mathml-sanitize.mjs', import.meta.url);
const source = (await readFile(enginePath, 'utf8')).replace("'./rulings.mjs'", JSON.stringify(rulingsPath.href))
  .replace("'./mathml-sanitize.mjs'", JSON.stringify(sanitizerPath.href));
globalThis.window = {};
globalThis.localStorage = { getItem: () => null };
globalThis.Worker = class { postMessage() {} };
await import(`data:text/javascript;base64,${Buffer.from(source).toString('base64')}`);
const papers = window.inkEngine.papers();
assert.equal(papers.length, 72);
const seyes = window.inkEngine.paperGeometry('fr-seyes-2', 1800, 190);
assert.ok(seyes);
const count = role => seyes.strokes.filter(layer => layer.role === role).reduce((sum, layer) => sum + layer.segments.length, 0);
assert.ok(count('major') >= 2, 'Seyès should show multiple major lines');
assert.ok(count('minor') >= 4, 'Seyès should show its smaller interlines');
assert.ok(count('vertical') >= 10, 'Seyès should show its vertical ruling');
assert.ok(Math.abs(seyes.scale * 2 - 30) < 0.01, 'Standard Seyès interline should match the configured lowercase height');
const baseline = 190 * 0.67;
assert.ok(seyes.strokes.filter(layer => layer.role === 'major').some(layer =>
  layer.segments.some(segment => Math.abs(segment[1] * seyes.scale - baseline) < 0.01)),
  'Seyès major line should align with the writing baseline');
const fine = window.inkEngine.paperGeometry('fr-seyes-2', 1800, 190, 16);
const large = window.inkEngine.paperGeometry('fr-seyes-2', 1800, 190, 48);
assert.ok(Math.abs(fine.scale * 2 - 16) < 0.01 && Math.abs(large.scale * 2 - 48) < 0.01);
assert.ok(fine.strokes.find(layer => layer.role === 'vertical').segments.length >
  large.strokes.find(layer => layer.role === 'vertical').segments.length, 'Guide size should change ruling density');
for (const geometry of [fine, large]) {
  assert.ok(geometry.strokes.filter(layer => layer.role === 'major').some(layer =>
    layer.segments.some(segment => Math.abs(segment[1] * geometry.scale - baseline) < 0.01)),
  'Changing guide size must preserve the baseline');
}
assert.equal(window.inkEngine.paperGeometry('missing', 1800, 190), null);
assert.equal(window.inkEngine.paperGeometry('fr-seyes-2', 0, 190), null);
console.log('Paper geometry: 72 choices; Seyès major, minor and vertical rulings verified');
