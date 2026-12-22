const assert = require('node:assert/strict');
const path = require('node:path');
const { chromium } = require('playwright');

// Supply an unpacked demo reader and model/ tree locally. Intercept both
// pinned origins before loading the unmodified prototype and module worker.
(async () => {
  assert.ok(process.argv[2], 'Pass the local recognition demo directory');
  const demo = path.resolve(process.argv[2]);
  const root = path.resolve(__dirname, '..');
  const app = 'http://localhost:8378';
  const browser = await chromium.launch({headless: true});
  try {
    const context = await browser.newContext({viewport:{width:390,height:844},hasTouch:true,deviceScaleFactor:2});
    const page = await context.newPage();
    const errors = [];
    page.on('pageerror', err => errors.push(err.message));
    await context.route('**/*', route => {
      const url = new URL(route.request().url());
      let file;
      if (url.origin === app && /^\/(prototype\/[\w.-]+|android\/app\/src\/main\/assets\/mathml-sanitize.mjs)$/.test(url.pathname)) {
        file = path.join(root, url.pathname);
      } else if (url.origin === 'https://inkcommons.github.io' && url.pathname.startsWith('/recognition/demo/')) {
        file = path.join(demo, url.pathname.slice('/recognition/demo/'.length));
      } else if (url.origin === 'https://huggingface.co') {
        const match = url.pathname.match(/^\/InkCommons\/inkcommons-recognition-preview\/resolve\/[a-f0-9]{40}\/(.*)$/);
        if (match) file = path.join(demo, 'model', match[1]);
      }
      if (!file) { errors.push(url.pathname); return route.abort(); }
      return route.fulfill({ path: file, headers: {'Access-Control-Allow-Origin': '*'} });
    });
    await page.goto(app + '/prototype/index.html');
    await page.locator('#settings-open').tap();
    await page.locator('#preview-auto').uncheck();
    await page.locator('#settings-close').tap();
    const canvas = page.locator('#ink');
    const word = require('../desktop/macos/Tests/fixtures/bonjour.json')
      .map(stroke => stroke.map(({x, y}) => [x, y]));
    const paths = [
      [[144,45],[164,25],[164,75]], [[104,95],[234,95]], [[119,145],[139,115],[139,160]],
      [[164,137],[199,137]], [[182,120],[182,155]], [[208,127],[229,153]], [[229,127],[208,153]],
    ];
    const pen = await context.newCDPSession(page);
    async function draw(sample) {
      await page.locator('#clear').tap();
      const box = await canvas.boundingBox();
      for (const stroke of sample) {
        for (const [i,[x,y]] of stroke.entries()) {
          const point = {x: x+box.x,y: y+box.y, pointerType:'pen',button:'left'};
          await pen.send('Input.dispatchMouseEvent',{...point,type:i?'mouseMoved':'mousePressed',buttons:1,force:0.5});
          if (i===stroke.length-1) await pen.send('Input.dispatchMouseEvent',{...point,type:'mouseReleased',buttons:0});
        }
      }
    }
    const mode = page.locator('#input-mode');
    for (const type of ['text','number','alphanumeric','inline-math','auto','formula']) {
      const fraction = type === 'auto' || type === 'formula';
      await mode.selectOption(type);
      await draw(fraction ? paths : type === 'text' ? word : [paths[0]]);
      await page.locator('#read').tap({timeout:15000});
      await page.waitForFunction(() => !document.querySelector('#read').disabled, null, {timeout:15000});
      const result = await page.locator('#text').inputValue();
      assert.ok(result, type + ' produced no reading: ' + await page.locator('#status').textContent());
      if (fraction) {
        const expected = '\\frac{1}{1+x}';
        assert.equal(result.replace(/\s/g, ''), type === 'auto' ? '$' + expected + '$' : expected);
        assert.equal(await page.locator('#alternatives > :first-child mfrac').count(), 1);
        if (type === 'auto') {
          const readings = await page.locator('#alternatives > *').evaluateAll(nodes => nodes.map(n => n.dataset.reading));
          assert.ok(readings.slice(1).some(value => !value.includes('$')), 'keep the ordinary reading available');
        }
      } else assert.equal(result, type === 'text' ? 'bonjour' : '1');
      console.log(type, result);
    }
    assert.deepEqual(errors, []);
    if (process.argv[3]) await page.screenshot({path:process.argv[3],fullPage:true});
  } finally { await browser.close(); }
})().catch(err => { console.error(err); process.exitCode = 1; });
