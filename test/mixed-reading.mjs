import assert from 'node:assert/strict';
import { hasFractionShape, mixedReading, fractionFallback } from '../prototype/mixed-reading.mjs';
const line = points => points.map(([x, y]) => ({ x, y }));
const strokes = [line([[0,10],[10,20]]), line([[40,0],[40,10]]), line([[30,20],[70,20]]),
  line([[40,30],[40,40]]), line([[50,32],[60,32]]), line([[55,27],[55,38]]), line([[80,10],[90,20]])];
const page = { layout: { lines: [{ strokes: [0,6] }], unresolved: [], drawings: [], overflow: false },
  math: [{ strokes: [1,2,3], result: { candidates: [{ latex: '\\frac{1}{1}' }] } },
    { strokes: [4,5], result: { candidates: [{ latex: '+' }] } }] };
const textReader = { recognize: async ink => ({ candidates: [{ text: ink[0][0].x === 0 ? 'before' : 'after' }] }) };
const mathReader = { recognize: async ink => { assert.equal(ink.length, 5); return { candidates: [{ latex: '\\frac{1}{1+1}' }] }; } };
assert.equal(hasFractionShape(strokes), true);
assert.equal(await mixedReading(strokes, page, textReader, {}, mathReader), 'before $\\frac{1}{1+1}$ after');
assert.equal(await fractionFallback(strokes, textReader, {}, mathReader), 'before $\\frac{1}{1+1}$ after');
const alternatives = { recognize: async () => ({ candidates: [{ latex: '\\frac{1}{1+1}' }, { latex: '\\frac{1}{1+x}' }] }) };
assert.deepEqual(await fractionFallback(strokes, textReader, {}, alternatives, true), ['before $\\frac{1}{1+1}$ after', 'before $\\frac{1}{1+x}$ after']);
const crossing = structuredClone(strokes); crossing[0] = line([[20, 10], [35, 20]]);
assert.equal(await fractionFallback(crossing, textReader, {}, mathReader), null);
const overhang = structuredClone(strokes); overhang[3] = line([[28, 30], [40, 40]]);
assert.equal(await fractionFallback(overhang, textReader, {}, mathReader), 'before $\\frac{1}{1+1}$ after');
const largerOverhang = structuredClone(strokes); largerOverhang[3] = line([[25, 30], [40, 40]]);
assert.equal(await fractionFallback(largerOverhang, textReader, {}, mathReader), 'before $\\frac{1}{1+1}$ after');
const ambiguousOverhang = structuredClone(strokes); ambiguousOverhang[3] = line([[23, 30], [40, 40]]);
assert.equal(await fractionFallback(ambiguousOverhang, textReader, {}, mathReader), null);
const duplicate = structuredClone(page); duplicate.math[0].strokes.push(0);
assert.equal(await mixedReading(strokes, duplicate, textReader, {}, mathReader), null);
const omitted = structuredClone(page); omitted.layout.lines[0].strokes.pop();
assert.equal(await mixedReading(strokes, omitted, textReader, {}, mathReader), null);
const unresolved = structuredClone(page); unresolved.layout.unresolved.push(0);
assert.equal(await mixedReading(strokes, unresolved, textReader, {}, mathReader), null);
const overlap = structuredClone(page); overlap.layout.lines[0].strokes = [0, 4, 6]; overlap.math[1].strokes = [5];
assert.equal(await mixedReading(strokes, overlap, textReader, {}, mathReader), null);
assert.equal(hasFractionShape([line([[0,0],[10,10]])]), false);
console.log('Mixed reading keeps all strokes or rejects unsafe partitions');

const fraction = strokes.slice(1, 4);
const whole = {
  latex: '\\frac{1}{1}', unassigned: [],
  symbols: [1, 0, 2].map(stroke => ({label: stroke === 1 ? '-' : '1', ink: [{stroke, start: 0, end: 2}]})),
  relations: [{parent: 0, child: 1, relation: 'Above'}, {parent: 0, child: 2, relation: 'Below'}],
};
function standalone(candidate) {
  return fractionFallback(fraction, {recognize: assert.fail}, {}, {
    recognize: async ink => {
      assert.deepEqual(ink, fraction);
      return {candidates:[candidate]};
    }
  });
}
assert.equal(await standalone(whole), '$\\frac{1}{1}$');
assert.deepEqual(await fractionFallback(fraction, {recognize: assert.fail}, {}, {
  recognize: async () => ({candidates: [null, {latex: 'T'}, whole, whole]}),
}, true), ['$\\frac{1}{1}$']);
for (const damage of [
  c => { c.unassigned = [2]; },
  c => { c.symbols[1].ink[0].end = 1; },
  c => { c.symbols[2].ink = c.symbols[1].ink; },
  c => { c.symbols[1].ink[0].stroke = 3; },
  c => { c.symbols[0].label = 'T'; },
  c => { c.relations.pop(); },
  c => { c.relations[0].relation = 'Right'; },
  c => { c.relations[1].child = 1; },
  c => { c.relations.reverse(); c.relations[0].relation = 'Above'; c.relations[1].relation = 'Below'; },
  c => { c.latex = 'x+\\frac{1}{1}'; },
  c => { delete c.symbols; },
]) {
  const damaged = structuredClone(whole);
  damage(damaged);
  assert.equal(await standalone(damaged), null);
}
console.log('Standalone fractions require a complete graph and full stroke coverage');

// A wide denominator can extend a little past a short bar. The synthetic
// Cursive 1/2 in the website suite extends 15.4% past its left edge.
const wide = [fraction[0], fraction[1], line([[23.8, 30], [65, 40]])];
const single = {recognize: async () => ({candidates: [whole]})};
assert.equal(await fractionFallback(wide, textReader, {}, single), '$\\frac{1}{1}$');
assert.equal(await fractionFallback([strokes[0], ...wide], textReader, {}, single), null);
assert.equal(await fractionFallback([...wide.slice(0, 2), line([[21, 30], [65, 40]])], textReader, {}, single), null);
