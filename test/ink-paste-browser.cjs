const assert = require('node:assert/strict');
const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { chromium } = require('playwright');
const root = path.resolve(__dirname, '../desktop/macos/MathEditor');
const server = http.createServer((req, res) => {
  const name = decodeURIComponent(new URL(req.url, 'http://localhost').pathname).replace(/^\//, '') || 'paste.html';
  const file = path.resolve(root, name);
  if (!file.startsWith(root + path.sep) || !fs.existsSync(file) || !fs.statSync(file).isFile()) return res.writeHead(404).end();
  const ext = path.extname(file);
  res.writeHead(200, {'Content-Type': ext === '.html' ? 'text/html' : ext === '.wasm' ? 'application/wasm' : 'text/javascript'});
  fs.createReadStream(file).pipe(res);
});
(async () => {
  await new Promise(resolve => server.listen(0, '127.0.0.1', resolve));
  const browser = await chromium.launch({headless: true});
  try {
    const page = await browser.newPage();
    const outside = [];
    await page.route('**/*', route => {
      if (!route.request().url().startsWith(`http://127.0.0.1:${server.address().port}/`)) { outside.push(route.request().url()); return route.abort(); }
      return route.continue();
    });
    await page.goto(`http://127.0.0.1:${server.address().port}/`);
    await page.waitForFunction(() => !!window.inkPaste);
    for (const [kind, text, id] of [['text', 'bonjour', 1], ['formula', '\\frac{1}{1-x}', 2]]) {
      assert.equal(await page.evaluate(([t,k,i]) => window.inkPaste.submit(t,k,i), [text,kind,id]), true);
      const result = await page.waitForFunction(() => window.inkPaste.poll());
      const value = await result.jsonValue();
      assert.equal(value.id, id); assert.ok(value.strokes.length > 1, JSON.stringify(value));
    }
    assert.equal(await page.evaluate(() => window.inkPaste.submit('premier', 'text', 3)), true);
    await page.evaluate(() => window.inkPaste.cancel());
    await page.waitForFunction(() => window.inkPaste.submit('second', 'text', 4));
    const later = await page.waitForFunction(() => window.inkPaste.poll());
    assert.equal((await later.jsonValue()).id, 4, 'cancelled results must not leak into a later session');
    assert.deepEqual(outside, []);
    console.log('Paste generators produce local text and formula ink without external requests');
  } finally { await browser.close(); server.close(); }
})().catch(error => { console.error(error); process.exitCode = 1; });
