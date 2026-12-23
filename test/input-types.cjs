const assert = require('node:assert/strict');
const fs = require('node:fs');
const vm = require('node:vm');
const calls = [];
const posted = [];
const line = { recognize: async (ink, options) => { calls.push(['line', options]); return { candidates: [{ text: 'line result' }] }; } };
const math = { recognize: async (ink, options) => { calls.push(['math', options]); return { candidates: [{ text: 'x+1' }] }; } };
const formula = { recognize: async (ink, options) => { calls.push(['formula', options]); return { candidates: [{ latex: '\\frac{1}{2}', mathml: '<math><mfrac/></math>' }] }; } };
const stub = { loadRecognizer: async () => ({ reader: line, options: { languages: ['fr'], lmWeight: .35 } }), loadMathReader: async () => math, loadFormulaReader: async () => formula };
const source = fs.readFileSync('prototype/worker.js', 'utf8').replace("import { hasFractionShape, mixedReading, fractionFallback } from './mixed-reading.mjs';", '').replace("await import('https://inkcommons.github.io/recognition/demo/model.js')", 'await Promise.resolve(stub)');
const context = { stub, hasFractionShape: () => false, mixedReading: () => null, fractionFallback: () => null, self: {}, postMessage: value => posted.push(value), Promise };
vm.createContext(context);
(async () => {
  await vm.runInContext(`(async () => { ${source} })()`, context);
  assert.equal(posted[0].type, 'ready');
  for (const [type, expected] of [['auto', 'line'], ['text', 'line'], ['number', 'line'], ['alphanumeric', 'math'], ['inline-math', 'math'], ['formula', 'formula']]) {
    await context.self.onmessage({ data: { type: 'read', strokes: [[{x:1,y:1}]], revision: 1, outputType: type } });
    const [reader, opts] = calls.at(-1);
    assert.equal(reader, expected);
    assert.equal(posted.at(-1).type, 'result');
    if (type !== 'formula') assert.equal(opts.outputType, type);
    if (type === 'number') assert.equal(opts.lmWeight, undefined);
    if (type === 'formula') {
      assert.equal(opts.maxCandidates, 16);
      assert.equal(posted.at(-1).candidates[0], '\\frac{1}{2}');
      assert.equal(posted.at(-1).mathmls[0].mathml, '<math><mfrac/></math>');
    }
  }
  formula.recognize = async (_ink, options) => {
    calls.push(['formula', options]);
    return { candidates: Array.from({length: 17}, (_, i) => ({latex: `x_${Math.max(0, i - 1)}`})) };
  };
  await context.self.onmessage({ data: { type: 'read', strokes: [[{x:1,y:1}]], revision: 5, outputType: 'formula' } });
  assert.equal(posted.at(-1).candidates.length, 16, 'show distinct formula readings beyond four');
  assert.equal(posted.at(-1).candidates[0], 'x_0');
  assert.equal(posted.at(-1).candidates[15], 'x_15');
  stub.readFormulaSystem = async () => { throw new Error('Preview unavailable'); };
  await context.self.onmessage({ data: { type: 'read', strokes: [], revision: 6, outputType: 'formula' } });
  assert.equal(posted.at(-1).type, 'result');
  assert.equal(posted.at(-1).candidates[0], 'x_0');
  delete stub.readFormulaSystem;
  context.hasFractionShape = () => true;
  context.mixedReading = async () => 'text $\\frac{1}{1+x}$';
  formula.recognizePage = async () => ({});
  await context.self.onmessage({ data: { type: 'read', strokes: [[{x:1,y:1}]], revision: 3, outputType: 'auto' } });
  assert.equal(posted.at(-1).candidates[0], 'text $\\frac{1}{1+x}$');
  assert.equal(posted.at(-1).candidates[1], 'line result');
  context.fractionFallback = async () => ['text $\\frac{1}{1+x}$', 'text $\\frac{1}{1+y}$'];
  await context.self.onmessage({ data: { type: 'read', strokes: [[{x:1,y:1}]], revision: 4, outputType: 'auto' } });
  assert.equal(posted.at(-1).candidates[0], 'text $\\frac{1}{1+x}$');
  assert.equal(posted.at(-1).candidates[1], 'text $\\frac{1}{1+y}$');
  assert.equal(posted.at(-1).candidates[2], 'line result');
  await context.self.onmessage({ data: { type: 'read', strokes: [], revision: 2, outputType: 'invalid' } });
  assert.equal(posted.at(-1).type, 'failure');
  console.log('Six input types routed to their intended readers');
})().catch(error => { console.error(error); process.exitCode = 1; });
