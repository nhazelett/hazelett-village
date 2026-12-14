const { chromium } = require('playwright');
const { pathToFileURL } = require('node:url');
const assert = require('node:assert/strict');

(async () => {
  const browser = await chromium.launch({
    executablePath: process.env.CHROMIUM_PATH || undefined,
    args: ['--enable-unsafe-swiftshader']
  });
  try {
    const page = await browser.newPage({viewport:{width:1140,height:780}, offline:true});
    const errors = [];
    page.on('pageerror', e => errors.push(e.message.slice(0,250)));
    page.on('console', msg => {
      if(msg.type()==='error') errors.push(msg.text().slice(0,250));
    });
    page.on('request', req => {
      if(/^https?:/.test(req.url())) errors.push('Unexpected network request');
    });
    await page.goto(pathToFileURL('dist/Village-Asset-Studio.html').href);
    const get = id => page.locator('#'+id);
    await get('notice').waitFor({state:'hidden', timeout:12000}).catch(async err => {
      console.error(await get('notice').innerText(), errors);
      throw err;
    });
    const models = await get('asset').locator('option').evaluateAll(opts => opts.map(o=>o.value));
    assert.ok(models.includes('bench') && models.includes('settler'));
    const clips = await get('clip').locator('option').allTextContents();
    assert.ok(clips.some(name => /walk/i.test(name)));
    console.log('Settler', await get('metrics').textContent(), clips);
    if(process.env.CAPTURE) await page.screenshot({path:'dist/settler.png'});
    for (const label of clips) await get('clip').selectOption({label});
    for (const id of ['play','bones','wire','spin']) await get(id).click();
    assert.equal(await get('play').innerText(),'Play');
    assert.equal(await get('bones').getAttribute('aria-pressed'),'true');
    await get('reset').click();
    assert.equal(await get('spin').getAttribute('aria-pressed'),'false');
    await get('light').selectOption({label:'Moonlight'});
    for (const model of models.slice(1)) {
      await get('asset').selectOption(model);
      assert.equal(await get('clip').isDisabled(),true);
      assert.match(await get('metrics').innerText(),/\d+ triangles/);
      assert.equal((await get('name').innerText()).toLowerCase(),model.replaceAll('_',' '));
    }
    console.log('Inspected', models.length-1,'cabin kit pieces');
    await get('file').setInputFiles({name:'broken.glb',mimeType:'model/gltf-binary',buffer:Buffer.from('bad')});
    await get('notice').waitFor({state:'visible'});
    assert.match(await get('notice').innerText(),/Could not open/);
    await get('file').setInputFiles('../../game/characters/settler.glb');
    await get('notice').waitFor({state:'hidden'});
    assert.equal(await get('asset').inputValue(),'local');
    assert.equal(await get('clip').isEnabled(),true);
    await page.setViewportSize({width:390,height:844});
    await get('asset').selectOption('bench');
    assert.ok(await page.evaluate(() => document.documentElement.scrollWidth <= innerWidth));
    if(process.env.CAPTURE) await page.screenshot({path:'dist/mobile.png',fullPage:true});
    assert.deepEqual(errors,[]);
    console.log('PASS offline preview, clips, controls, local file, invalid file, narrow layout');
  } finally {
    await browser.close();
  }
})().catch(error => {console.error(error); process.exitCode=1});
