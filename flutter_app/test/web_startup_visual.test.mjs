import assert from 'node:assert/strict';
import {createRequire} from 'node:module';
const {chromium}=createRequire(process.env.STARTUP_PLAYWRIGHT_PACKAGE)('playwright');
const browser=await chromium.launch({headless:true,args:['--no-sandbox']});
try{
 for(const [width,height] of [[390,844],[1280,800],[360,320]]){
  const context=await browser.newContext({viewport:{width,height},serviceWorkers:'block'});
  const page=await context.newPage();
  await page.route('**/flutter_bootstrap.js',r=>r.fulfill({contentType:'application/javascript',body:''}));
  await page.goto('http://127.0.0.1:8939/index.html');
  const box=page.locator('#tuktuk-web-startup img');
  await box.evaluate(async img=>{await img.decode()});
  const metrics=await box.evaluate(img=>({w:img.clientWidth,h:img.clientHeight,nw:img.naturalWidth,nh:img.naturalHeight,fit:getComputedStyle(img).objectFit,center:img.getBoundingClientRect().x+img.clientWidth/2}));
  assert.equal(metrics.nw,246);assert.equal(metrics.nh,322);assert.equal(metrics.fit,'contain');
  assert.ok(metrics.w<=340&&metrics.w<width&&metrics.h<=Math.min(280,height*.42)+1);
  assert.ok(Math.abs(metrics.center-width/2)<2);
  assert.ok(Math.abs(metrics.w/metrics.h-246/322)<0.08);
  assert.equal(await page.locator('#tuktuk-web-startup strong').count(),0);
  assert.equal(await box.getAttribute('alt'),'TukTuk Conductor');
  assert.equal(await page.locator('[data-startup-note]').textContent(),'Preparando tu jornada');
  if(process.env.STARTUP_SCREENSHOTS)await page.screenshot({path:process.env.STARTUP_SCREENSHOTS+'/startup-vertical-approved-'+width+'x'+height+'.png'});
  const horizontal=await box.evaluate(async img=>{const c=document.createElement('canvas');c.width=396;c.height=162;const ctx=c.getContext('2d');ctx.fillStyle='#2dd4a3';ctx.fillRect(16,20,364,122);img.src=c.toDataURL('image/png');await img.decode();return {w:img.clientWidth,h:img.clientHeight,center:img.getBoundingClientRect().x+img.clientWidth/2};});
  assert.ok(horizontal.w<=340&&horizontal.w<width&&horizontal.h<=Math.min(280,height*.42)+1);
  assert.ok(Math.abs(horizontal.center-width/2)<2);
  assert.ok(Math.abs(horizontal.w/horizontal.h-396/162)<0.08);
  if(process.env.STARTUP_SCREENSHOTS)await page.screenshot({path:process.env.STARTUP_SCREENSHOTS+'/startup-horizontal-fixture-'+width+'x'+height+'.png'});
  await page.evaluate(()=>window.tuktukFinishStartup());
  await page.locator('#tuktuk-web-startup').waitFor({state:'detached'});
  await context.close();
 }
 console.log('PASS: responsive official startup artwork, loading status and completion; no remote services');
}finally{await browser.close();}
