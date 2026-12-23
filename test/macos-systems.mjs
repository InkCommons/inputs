import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { basename, join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';

const demo = resolve(process.argv[2]);
const requests = [];
globalThis.fetch = async url => {
  const asset = new URL(url);
  requests.push(basename(asset.pathname));
  if (asset.protocol === 'file:') return new Response(readFileSync(asset));
  assert.equal(asset.origin, 'https://huggingface.co');
  const relative = asset.pathname.match(/^\/InkCommons\/inkcommons-recognition-preview\/resolve\/[a-f0-9]{40}\/(.+)$/);
  assert.ok(relative);
  return new Response(readFileSync(join(demo, 'model', relative[1])));
};

function stage(directory, preview) {
  mkdirSync(directory, { recursive: true });
  execFileSync('sh', ['desktop/macos/stage-reader.sh', directory], {
    env: { ...process.env, INKCOMMONS_RECOGNIZER_DIR: demo, INKCOMMONS_SYSTEMS_PREVIEW: preview ? '1' : '0' },
  });
}

async function worker(directory) {
  globalThis.self = {};
  const messages = [];
  globalThis.postMessage = value => messages.push(value);
  await import(pathToFileURL(join(directory, 'worker.js')));
  assert.deepEqual(messages.pop(), { type: 'ready' });
  const handler = self.onmessage;
  return async (strokes, outputType = 'formula') => {
    globalThis.postMessage = value => messages.push(value);
    const original = structuredClone(strokes);
    await handler({ data: { type: 'read', outputType, strokes, revision: 42 } });
    assert.deepEqual(strokes, original);
    assert.equal(messages.length, 1);
    const result = messages.pop();
    assert.equal(result.type, 'result', result.message);
    assert.equal(result.revision, 42);
    return result;
  };
}

const equation = [[[23,0],[30,23]],[[31,0],[22,23]],[[39,9],[53,9]],[[39,14],[53,14]],[[57,7],[65,0],[65,23]]];
function system(count, slope = 0) {
  const brace = [[10,0],[5,10],[5,40],[0,50],[5,60],[5,90],[10,100]]
    .map(([x,y]) => ({ x: x * count / 2, y: y * count / 2 }));
  const lines = Array.from({ length: count }, (_, index) => equation.map(path => path.map(([x,y]) => {
    const left = slope ? 27 + (x - 22) * 1.85 : x + (count === 2 ? 0 : 5 * count);
    const top = count === 2 ? 10 + index * 55 : 12 + index * 50;
    return { x: left, y: slope ? 4 + 50 * index + y * 1.85 + slope * left : top + y };
  })));
  return [...(count === 2 ? lines : lines.reverse()).flat(), brace];
}

const scratch = mkdtempSync(join(tmpdir(), 'inkcommons-systems-'));
try {
  const base = join(scratch, 'base', 'recognizer');
  const preview = join(scratch, 'preview', 'recognizer');
  stage(base, false);
  stage(preview, true);
  assert.deepEqual(readFileSync(join(preview, 'systems-notices.txt')), readFileSync(join(demo, 'notices.txt')));
  const before = await worker(base);
  const after = await worker(preview);
  assert.deepEqual(readFileSync(join(preview, 'math.wasm')), readFileSync(join(base, 'math.wasm')));
  const single = system(2).slice(0, 5);
  for (const type of ['auto', 'text', 'number', 'alphanumeric', 'inline-math', 'formula']) {
    assert.deepEqual(await after(single, type), await before(single, type), type);
  }
  assert.ok(!requests.includes('math-279.wasm'));
  for (const count of [2, 3, 4, 5, 6]) {
    for (const slope of count === 3 ? [0, 0.16, -0.16] : [0]) {
      const ink = system(count, slope);
      const result = await after(ink);
      const latex = '\\begin{cases}' + Array(count).fill('x = 1').join(' \\\\ ') + '\\end{cases}';
      assert.deepEqual(result.candidates, [latex], 'rows=' + count + ', slope=' + slope);
      assert.equal(result.mathmls[0].latex, latex);
      const { mathml } = result.mathmls[0];
      assert.match(mathml, /<mo stretchy="true">\{<\/mo><mtable>/);
      assert.equal(mathml.split('<mtr><mtd>').length - 1, count);
      assert.ok(mathml.endsWith('</mtable></mrow></math>'));
      assert.ok(!mathml.includes('<mo>}</mo>'));
    }
  }
  assert.equal(requests.filter(name => name === 'math-279.wasm').length, 1);
  const noBrace = system(3).slice(0, -1);
  assert.deepEqual(await after(noBrace), await before(noBrace));
  const bridged = [...system(3), [{ x: 40, y: 1 }, { x: 40, y: 145 }]];
  assert.deepEqual(await after(bridged), await before(bridged));
  const missing = system(3);
  missing.splice(7, 2);
  assert.deepEqual(await after(missing), await before(missing));
  // A new installation must not reuse a previous worker's validated module.
  const damaged = join(scratch, 'damaged', 'recognizer');
  stage(damaged, true);
  writeFileSync(join(damaged, 'math-279.wasm'), 'bad module');
  const fallback = await worker(damaged);
  assert.deepEqual(await fallback(system(2)), await before(system(2)));
  stage(preview, false);
  for (const file of ['math-279.wasm', 'systems.mjs', 'system-rows.mjs', 'systems-notices.txt']) {
    assert.ok(!existsSync(join(preview, file)));
  }
  assert.deepEqual(readFileSync(join(preview, 'worker.js')), readFileSync(join(base, 'worker.js')));
  // Reusing a build directory without a bundled reader must restore the
  // public worker and remove any local model entry point.
  execFileSync('sh', ['desktop/macos/stage-reader.sh', preview], {
    env: { ...process.env, INKCOMMONS_RECOGNIZER_DIR: '', INKCOMMONS_SYSTEMS_PREVIEW: '0' },
  });
  assert.deepEqual(readFileSync(join(preview, 'worker.js')), readFileSync('prototype/worker.js'));
  assert.ok(!existsSync(join(preview, 'model.js')));
  console.log('Offline Mac worker: all six modes, 2–6 rows, slopes, abstentions and opt-out passed.');
} finally {
  rmSync(scratch, { recursive: true, force: true });
}
