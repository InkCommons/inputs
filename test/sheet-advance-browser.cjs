const assert = require('node:assert/strict');
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { chromium } = require('playwright');
const root = path.resolve(__dirname, '../prototype');
const mime = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.css': 'text/css' };
const server = http.createServer((req, res) => {
  const name = req.url === '/' ? 'index.html' : req.url.slice(1);
  if (!['index.html', 'main.js', 'style.css', 'sheet-navigation.mjs', 'eraser.mjs'].includes(name)) { res.writeHead(404).end(); return; }
  res.writeHead(200, { 'Content-Type': mime[path.extname(name)] }); fs.createReadStream(path.join(root, name)).pipe(res);
});
(async () => {
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  const browser = await chromium.launch({ headless: true });
  try {
    const page = await browser.newPage({ viewport: { width: 900, height: 900 } });
    await page.addInitScript(() => {
      window.Worker = class { constructor() { setTimeout(() => this.onmessage?.({ data: { type: 'ready' } }), 0); } postMessage() {} };
    });
    await page.goto(`http://127.0.0.1:${server.address().port}/`);
    await page.locator('#settings-open').click();
    await page.locator('#auto').check();
    await page.locator('#preview-auto').uncheck();
    await page.locator('#settings-close').click();
    const sheet = page.locator('#sheet');
    const box = await sheet.boundingBox();
    const width = await sheet.evaluate(el => el.clientWidth);
    async function stroke(fraction) {
      const x = box.x + 2 + width * fraction, y = box.y + 75;
      await page.mouse.move(x, y); await page.mouse.down(); await page.mouse.move(x + 2, y + 4); await page.mouse.up();
    }
    await stroke(.82);
    await page.waitForTimeout(200);
    assert.equal(await sheet.evaluate(el => el.scrollLeft), 0, 'scroll moved before the pause');
    await stroke(.5);
    await page.waitForTimeout(1200);
    assert.equal(await sheet.evaluate(el => el.scrollLeft), 0, 'new stroke failed to cancel automatic movement');
    await stroke(.82);
    await page.waitForTimeout(1200);
    const scroll = await sheet.evaluate(el => el.scrollLeft);
    assert.ok(scroll >= width * .6 && scroll <= width * .8 + 1, `unexpected automatic movement ${scroll}`);
    assert.equal(await sheet.getAttribute('aria-busy'), 'true');
    const ink = page.locator('#ink');
    const before = await ink.evaluate(el => el.toDataURL());
    const x = box.x + 2 + width * .5, y = box.y + 75;
    await page.mouse.move(x, y); await page.mouse.down();
    await page.waitForTimeout(800);
    await page.mouse.move(x + 8, y + 5); await page.mouse.up();
    assert.equal(await ink.evaluate(el => el.toDataURL()), before, 'a gesture started during the wait produced ink');
    await stroke(.5);
    assert.notEqual(await ink.evaluate(el => el.toDataURL()), before, 'a new gesture after the wait was rejected');
    await page.locator('#clear').click();
    await stroke(.82);
    await page.waitForTimeout(200);
    await page.locator('#forward').click();
    const manual = await sheet.evaluate(el => el.scrollLeft);
    await page.waitForTimeout(1200);
    assert.equal(await sheet.evaluate(el => el.scrollLeft), manual, 'automatic movement overrode manual navigation');
    await page.locator('#clear').click();
    await stroke(.82);
    await page.waitForTimeout(200);
    await page.locator('#read').click();
    await page.waitForTimeout(1200);
    assert.equal(await sheet.evaluate(el => el.scrollLeft), 0, 'manual recognition did not cancel automatic movement');
    console.log(`Browser auto-advance: delayed, cancelled by a new stroke, then moved ${scroll}/${width}px`);
  } finally { await browser.close(); await new Promise(resolve => server.close(resolve)); }
})().catch(err => { console.error(err); server.close(); process.exitCode = 1; });
