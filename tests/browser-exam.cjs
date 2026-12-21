// Optional integration test: install dev dependencies and set CHROMIUM_PATH.
const {chromium}=require('playwright-core');
const http=require('http'),fs=require('fs'),path=require('path'),assert=require('assert');
const root=path.resolve(__dirname,'..');
const executablePath=process.env.CHROMIUM_PATH;
if(!executablePath){console.error('Set CHROMIUM_PATH to a Chromium executable before running browser tests.');process.exit(1)}
const types={'.html':'text/html; charset=utf-8','.js':'text/javascript; charset=utf-8','.css':'text/css; charset=utf-8','.json':'application/json','.ttf':'font/ttf','.pdf':'application/pdf','.jpg':'image/jpeg'};
const server=http.createServer((req,res)=>{try{let pathname=decodeURIComponent(new URL(req.url,'http://localhost').pathname);let file=path.resolve(root,'.'+(pathname==='/'?'/index.html':pathname));if(!file.startsWith(root+path.sep)){res.writeHead(403).end();return}res.setHeader('Content-Type',types[path.extname(file)]||'application/octet-stream');let stream=fs.createReadStream(file);stream.on('error',()=>res.writeHead(404).end());stream.pipe(res)}catch{res.writeHead(400).end()}});
(async()=>{let browser;await new Promise(resolve=>server.listen(0,'127.0.0.1',resolve));try{
 browser=await chromium.launch({executablePath,headless:true,args:['--no-sandbox','--disable-dev-shm-usage','--no-zygote','--single-process']});
 const page=await browser.newPage({viewport:{width:1440,height:1000},acceptDownloads:true});let errors=[];page.on('pageerror',e=>errors.push(e.message));page.on('dialog',dialog=>dialog.accept());
 await page.goto(`http://127.0.0.1:${server.address().port}/`);await page.click('[data-action=editor]');
 await page.waitForFunction(()=>document.querySelector('#exam-page-status')?.textContent.includes('صفحة A4'));
 let initial=await page.evaluate(()=>({pages:document.querySelectorAll('#exam-preview-paper > .exam-page').length,print:document.querySelectorAll('.exam-print-only > .exam-page').length,questions:document.querySelectorAll('#exam-preview-paper .exam-question').length}));
 assert.equal(initial.pages,initial.print);assert.equal(initial.questions,6);
 await page.locator('details').nth(1).evaluate(el=>el.open=true);await page.locator('[data-exam-field=fontFamily]').selectOption('Amiri');await page.waitForTimeout(200);assert((await page.locator('#exam-preview-paper .exam-page').first().getAttribute('style')).includes('Amiri'));
 await page.locator('[data-exam-item="0,0,text"]').fill('سؤال طويل للاختبار '.repeat(300));await page.waitForTimeout(300);assert(await page.locator('#exam-preview-paper .exam-oversized').count()>0);assert((await page.locator('#exam-page-status').innerText()).includes('تنبيه'));
 await page.locator('[data-exam-item="0,0,text"]').fill('الصيغة Mg(OH)₂ والمعادلة 2H₂ + O₂ → 2H₂O');await page.waitForTimeout(300);assert.equal(await page.locator('#exam-preview-paper bdi[dir=ltr]').first().innerText(),'Mg(OH)₂');
 const pdf=await page.pdf({printBackground:true,preferCSSPageSize:true});assert.equal(pdf.subarray(0,4).toString(),'%PDF');
 const expectedPages=await page.locator('#exam-preview-paper > .exam-page').count(),downloads=[];page.on('download',download=>downloads.push(download));await page.click('[data-exam=png]');await page.waitForFunction(()=>!document.querySelector('[data-exam=png]').disabled,null,{timeout:60000});assert.equal(downloads.length,expectedPages);for(const download of downloads){assert.match(download.suggestedFilename(),/\.png$/);const bytes=await fs.promises.readFile(await download.path());assert.equal(bytes.readUInt32BE(16),2481);assert(bytes.readUInt32BE(20)>=3507&&bytes.readUInt32BE(20)<=3510)}
 assert.deepEqual(errors,[]);
 const mobile=await browser.newPage({viewport:{width:390,height:844}});mobile.on('pageerror',e=>errors.push(e.message));await mobile.goto(`http://127.0.0.1:${server.address().port}/`);await mobile.locator('.top [data-action=settings]').click();await mobile.selectOption('#grade','2');await mobile.click('[data-action=close-modal]');await mobile.click('[data-action=editor]');await mobile.waitForFunction(()=>document.querySelector('#exam-page-status')?.textContent.includes('صفحة A4'));await mobile.locator('#exam-answers').check();assert(await mobile.locator('#exam-preview-paper .answer').count()>0);await mobile.locator('[data-exam=fit]').click();assert(parseFloat(await mobile.locator('#exam-preview-paper').evaluate(el=>el.style.zoom))<100);assert.deepEqual(errors,[]);console.log('Browser: A4 pagination, oversized warning, fonts, RTL chemistry, PDF, PNG and mobile grade two passed.');
 }finally{if(browser)await browser.close();await new Promise(resolve=>server.close(resolve))}
})().catch(e=>{console.error(e);process.exitCode=1});
