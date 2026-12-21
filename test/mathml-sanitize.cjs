const assert = require('node:assert/strict');
const fs = require('node:fs');
const { chromium } = require('playwright');
(async () => {
  const browser = await chromium.launch({ headless: true });
  try {
    const page = await browser.newPage();
    const source = fs.readFileSync('android/app/src/main/assets/mathml-sanitize.mjs', 'utf8');
    const result = await page.evaluate(async source => {
      const { sanitizeMathML } = await import('data:text/javascript;base64,' + btoa(source));
      const ns = 'http://www.w3.org/1998/Math/MathML';
      return {
        valid: sanitizeMathML(`<math xmlns="${ns}"><mfrac data-symbol="2"><mn>1</mn><mi>x</mi></mfrac></math>`),
        script: sanitizeMathML(`<math xmlns="${ns}"><script>alert(1)</script></math>`),
        handler: sanitizeMathML(`<math xmlns="${ns}" onclick="alert(1)"><mn>1</mn></math>`),
        foreign: sanitizeMathML('<math xmlns="http://www.w3.org/1999/xhtml"><mi>x</mi></math>'),
      };
    }, source);
    assert.ok(result.valid.includes('<mfrac>') && !result.valid.includes('data-symbol'));
    assert.equal(result.script, null); assert.equal(result.handler, null); assert.equal(result.foreign, null);
    await page.setContent(result.valid);
    const verticallyStacked = await page.locator('mfrac').evaluate(fraction => {
      const top = fraction.children[0].getBoundingClientRect(), bottom = fraction.children[1].getBoundingClientRect();
      return top.width > 0 && bottom.width > 0 && top.top < bottom.top;
    });
    assert.equal(verticallyStacked, true);
    console.log('MathML structure preserved; unsafe markup rejected');
  } finally { await browser.close(); }
})().catch(error => { console.error(error); process.exitCode = 1; });
