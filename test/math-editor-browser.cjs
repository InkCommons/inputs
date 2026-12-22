const assert = require('node:assert/strict');
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { chromium } = require('playwright');
const root = path.resolve(__dirname, '../desktop/macos/MathEditor');
const server = http.createServer((req, res) => {
  const name = decodeURIComponent(new URL(req.url, 'http://localhost').pathname).replace(/^\//, '') || 'editor.html';
  const file = path.resolve(root, name);
  if (!file.startsWith(root + path.sep) || !fs.existsSync(file) || !fs.statSync(file).isFile()) return res.writeHead(404).end();
  const ext = path.extname(file);
  res.writeHead(200, {'Content-Type': ext === '.html' ? 'text/html' : ext === '.mjs' ? 'text/javascript' : ext === '.wasm' ? 'application/wasm' : 'font/woff2'});
  fs.createReadStream(file).pipe(res);
});
(async () => {
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  const browser = await chromium.launch({headless: true});
  try {
    const page = await browser.newPage({viewport: {width: 900, height: 900}});
    const outside = [];
    await page.route('**/*', route => {
      if (!route.request().url().startsWith(`http://127.0.0.1:${server.address().port}/`)) { outside.push(route.request().url()); return route.abort(); }
      return route.continue();
    });
    await page.addInitScript(() => { window.messages = []; window.webkit = { messageHandlers: { editor: { postMessage: value => window.messages.push(value) } } }; });
    await page.goto(`http://127.0.0.1:${server.address().port}/`);
    await page.waitForFunction(() => window.messages.some(x => x.action === 'ready'));
    async function applyFormula() {
      // Focus notifications can arrive on either side of the apply message.
      const start = await page.evaluate(() => window.messages.length);
      await page.locator('#apply').click();
      const result = await page.waitForFunction(index =>
        window.messages.slice(index).find(message => message.action === 'apply'), start);
      return result.jsonValue();
    }
    await page.evaluate(() => window.setFormula('\\frac{1}{1+x}'));
    assert.equal(await page.locator('math-field').evaluate(el => el.value), '\\frac{1}{1+x}');
    assert.equal(await page.evaluate(() => window.mathVirtualKeyboard.visible), true);
    await page.locator('.MLK__keycap[data-keycap-value="x"]').first().click();
    assert.notEqual(await page.locator('math-field').evaluate(el => el.value), '\\frac{1}{1+x}', 'the on-screen keyboard must edit the field');
    await page.locator('math-field').evaluate(el => { el.value = 'x^2'; el.dispatchEvent(new Event('input')); });
    await page.locator('#show-source').check();
    assert.equal(await page.locator('#latex-source').inputValue(), 'x^2');
    await page.locator('#latex-source').fill('x^3');
    assert.equal(await page.locator('math-field').evaluate(el => el.value), 'x^3');
    const result = await applyFormula();
    assert.equal(result.action, 'apply'); assert.equal(result.latex, 'x^3');
    assert.match(result.mathml, /<msup>/);
    await page.evaluate(() => window.setFormula('\\frac{3}{\\sqrt{1-x}}'));
    const fraction = await applyFormula();
    assert.equal(fraction.latex, '\\frac{3}{\\sqrt{1-x}}');
    assert.match(fraction.mathml, /<mfrac>/);
    assert.match(fraction.mathml, /<msqrt>/);
    await page.evaluate(() => window.setFormula('\\frac{1}{1+x}', 'ink'));
    const ink = await applyFormula();
    assert.equal(ink.latex, '\\frac{1}{1+x}');
    assert.ok(Array.isArray(ink.strokes) && ink.strokes.length > 1, 'handwriting mode must return separate strokes');
    assert.deepEqual(outside, []);
    console.log('Local MathField loads, edits and returns LaTeX with no external requests');
  } finally { await browser.close(); server.close(); }
})().catch(error => { console.error(error); process.exitCode = 1; });
