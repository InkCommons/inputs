const assert = require('node:assert/strict');
const path = require('node:path');
const { chromium } = require('playwright');

(async () => {
  const browser = await chromium.launch({headless: true});
  try {
    const page = await browser.newPage({ viewport: {width: 390, height: 840}, hasTouch: true });
    const origin = 'http://localhost:8378';
    const errors = [];
    page.on('pageerror', error => errors.push(error.message));
    await page.route('**/*', route => {
      const url = new URL(route.request().url());
      if (url.origin !== origin || !/^\/(prototype\/[\w.-]+|android\/app\/src\/main\/assets\/mathml-sanitize.mjs)$/.test(url.pathname)) {
        return route.abort();
      }
      return route.fulfill({ path: path.resolve(__dirname, '..', url.pathname.slice(1)) });
    });
    await page.addInitScript(() => {
      window.Worker = class {
        constructor() {
          window.calls = [];
          window.reply = (result = {}) => this.onmessage({data: {type: 'result',
            revision: window.calls.at(-1).revision, candidates: ['bonjour'], ...result}});
          setTimeout(() => this.onmessage({data: {type: 'ready'}}), 0);
        }
        postMessage(message) { window.calls.push(structuredClone(message)); }
      };
    });
    await page.goto(origin + '/prototype/index.html');
    const mode = page.locator('#input-mode');
    const sheet = page.locator('#ink');
    const modes = ['auto', 'text', 'number', 'alphanumeric', 'inline-math', 'formula'];
    assert.deepEqual(await mode.locator('option').evaluateAll(options => options.map(o => o.value)), modes);
    assert.equal(await mode.inputValue(), 'auto');
    await page.locator('#settings-open').tap();
    await page.locator('#preview-auto').uncheck();
    await page.locator('#settings-close').tap();
    const dot = async x => {
      const box = await sheet.boundingBox();
      await page.touchscreen.tap(box.x + x, box.y + 80);
    };
    await dot(55);
    await dot(130);
    for (const type of modes) {
      await mode.selectOption(type);
      await page.locator('#read').tap();
      assert.equal(await page.evaluate(() => calls.at(-1).outputType), type);
      if (type === 'formula') break;
      if (type === 'auto') await mode.selectOption('text');
      await page.evaluate(() => reply());
      if (type === 'auto') assert.equal(await page.locator('#alternatives button').count(), 0, 'old mode must not commit');
      else assert.equal((await page.evaluate(() => inkcommonsInsertState())).appendSpace, type === 'text');
    }
    const latex = '\\frac{1}{2}';
    await page.evaluate(formula => reply({ candidates: [formula, 'x'], mathmls: [
      {latex: formula, mathml: '<math xmlns="http://www.w3.org/1998/Math/MathML"><mfrac><mn>1</mn><mn>2</mn></mfrac></math>'},
      {latex: 'x', mathml: '<math xmlns="http://www.w3.org/1998/Math/MathML"><mi onclick="alert(1)">x</mi></math>'}
    ]}), latex);
    assert.equal(await page.locator('#alternatives mfrac').count(), 1);
    assert.equal(await page.locator('#alternatives button').last().textContent(), 'x');
    await page.locator('#alternatives button').first().tap();
    assert.equal(await page.locator('#text').inputValue(), latex);
    const mathSize = () => page.locator('#alternatives math').evaluate(el => parseFloat(getComputedStyle(el).fontSize));
    const normal = await mathSize();
    await page.locator('#settings-open').tap();
    await page.locator('#suggestion-size').selectOption('large');
    const large = await mathSize();
    await page.locator('#suggestion-size').selectOption('extra-large');
    assert.ok(normal < large && large < await mathSize());
    await page.locator('#render-math').uncheck();
    assert.equal(await page.locator('#alternatives math').count(), 0);
    assert.equal(await page.locator('#alternatives button').first().textContent(), latex);
    await page.locator('#render-math').check();
    await page.locator('#settings-close').tap();
    assert.equal(await page.locator('#text').inputValue(), latex);
    const before = await sheet.evaluate(el => el.toDataURL());
    await page.locator('#eraser').tap();
    const box = await sheet.boundingBox();
    await page.mouse.move(box.x + 30, box.y + 80);
    await page.mouse.down();
    assert.ok(await mode.isDisabled());
    assert.equal((await sheet.boundingBox()).y, box.y, 'the sheet must not shift beneath the pointer');
    assert.equal(await page.locator('#alternatives').evaluate(el => el.inert), true);
    await page.mouse.move(box.x + 145, box.y + 80);
    await page.mouse.up();
    assert.equal((await page.evaluate(() => inkcommonsInsertState())).state, 'empty');
    await page.locator('#undo').tap();
    assert.ok((await sheet.evaluate(el => el.toDataURL())) === before, 'one undo restores both dots');
    assert.ok(await mode.isEnabled());
    const restored = await sheet.boundingBox();
    await page.mouse.move(restored.x + 55, restored.y + 80);
    await page.mouse.down();
    await sheet.evaluate(el => el.dispatchEvent(new PointerEvent('pointercancel', {pointerId: 1})));
    await page.mouse.up();
    assert.ok((await sheet.evaluate(el => el.toDataURL())) === before, 'a cancelled gesture restores the ink');
    assert.ok(await mode.isEnabled());
    await page.locator('#read').tap();
    assert.equal(await page.evaluate(() => calls.at(-1).strokes.length), 2);
    await page.evaluate(() => reply());
    await dot(55);
    await page.locator('#clear').tap();
    await page.locator('#undo').tap();
    assert.equal((await page.evaluate(() => inkcommonsInsertState())).state, 'empty');
    await page.reload();
    assert.equal(await mode.inputValue(), 'formula');
    assert.equal(await page.locator('#suggestion-size').inputValue(), 'extra-large');
    for (const width of [320, 390, 768]) {
      await page.setViewportSize({width, height: 800});
      assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
    }
    assert.deepEqual(errors, []);
    console.log('Six modes, suggestion sizes, stale results, touch input, MathML fallback, multi-stroke undo and clear passed');
  } finally { await browser.close(); }
})().catch(err => { console.error(err); process.exitCode = 1; });
