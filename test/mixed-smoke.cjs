// Network-dependent integration test; all ink is generated inside this test.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const { chromium } = require('playwright');
(async () => {
  const browser = await chromium.launch({ headless: true });
  try {
    const page = await browser.newPage();
    await page.goto('https://inkcommons.github.io/recognition/demo/', { waitUntil: 'domcontentloaded' });
    const prose = JSON.parse(fs.readFileSync('desktop/macos/Tests/fixtures/bonjour.json'));
    const helper = fs.readFileSync('prototype/mixed-reading.mjs', 'utf8');
    const result = await page.evaluate(async ({ prose, helper }) => {
      const model = await import('./model.js');
      const { hasFractionShape, mixedReading, fractionFallback } = await import('data:text/javascript;base64,' + btoa(helper));
      const maths = await model.loadFormulaReader(false);
      const text = await model.loadRecognizer(false, 'fr');
      const line = points => points.map(([x, y], i) => ({ x, y, t: i * 20 }));
      const fraction = [line([[480,45],[500,25],[500,75]]), line([[440,95],[570,95]]),
        line([[455,145],[475,115],[475,160]]), line([[500,137],[535,137]]),
        line([[518,120],[518,155]]), line([[544,127],[565,153]]), line([[565,127],[544,153]])];
      const ink = [...prose, ...fraction];
      const analysed = await maths.recognizePage(ink, { maxCandidates: 1 });
      const mixed = await mixedReading(ink, analysed, text.reader, text.options, maths);
      const curved = [
        [[440,100],[470,101],[510,103],[540,101],[570,90]],
        [[440,106],[480,108],[520,105],[570,90]],
        [[440,105],[460,100],[480,98],[520,95],[570,90]],
      ];
      const fallbacks = [];
      for (const bar of curved) {
        const variant = [...ink]; variant[prose.length + 1] = line(bar);
        fallbacks.push(await fractionFallback(variant, text.reader, text.options, maths));
      }
      const protruding = [...ink];
      protruding[prose.length + 1] = line(curved[0]);
      protruding[prose.length + 2] = line([[426,145],[475,115],[475,160]]);
      const overhang = await fractionFallback(protruding, text.reader, text.options, maths);
      const withMark = [...prose, line([[80, 14], [87, 5]]), ...fraction];
      const marked = await fractionFallback(withMark, text.reader, text.options, maths);
      const damaged = structuredClone(analysed); damaged.layout.unresolved = [0];
      return { mixed, fallbacks, marked, overhang, plainFraction: hasFractionShape(prose), fractionFound: hasFractionShape(ink),
        rejected: await mixedReading(ink, damaged, text.reader, text.options, maths) };
    }, { prose, helper });
    assert.equal(result.plainFraction, false);
    assert.equal(result.fractionFound, true);
    assert.equal(result.mixed, 'bonjour $\\frac { 1 } { 1 + x }$');
    assert.deepEqual(result.fallbacks, Array(3).fill('bonjour $\\frac { 1 } { 1 + x }$'));
    assert.ok(result.marked?.includes('$\\frac { 1 } { 1 + x }$'));
    assert.ok(result.overhang?.includes('$\\frac'));
    assert.equal(result.rejected, null);
    console.log('Mixed synthetic prose and fraction recognized; unsafe partition rejected');
  } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exitCode = 1; });
