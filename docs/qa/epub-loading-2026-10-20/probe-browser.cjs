// Instrumentation-only research on the exact 1.0.0+71 APK JavaScript assets.
// This adds timestamps; it does not bypass readiness, change pagination, or
// replace the app renderer. All publication requests stay on an offline origin.
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const {chromium} = require(process.env.PLAYWRIGHT_MODULE_PATH);
const root = path.resolve('build/research/epub-latency-2026-10');
const phaseDetail = process.argv.includes('--phase-detail');
const books = JSON.parse(fs.readFileSync('build/research/epub-css-engine-runtime/index.json'));
const artifact = JSON.parse(fs.readFileSync(path.join(root, 'artifact.json')));
let originalEngine = fs.readFileSync(path.join(root, 'shipped/epub_page_engine.js'), 'utf8');
const inject = (needle, replacement) => {
  if (originalEngine.split(needle).length !== 2) throw Error('Instrumentation boundary changed: ' + needle);
  originalEngine = originalEngine.replace(needle, replacement);
};
inject('window.startEpub = async options => {', 'window.startEpub = async options => { window.__timing={start:performance.now()}; window.__mark=k=>__timing[k]=performance.now()-__timing.start;');
inject('await doc.fonts.ready;', 'await doc.fonts.ready; __mark("fontsReady");');
inject('    await frames();\n  };', '    __mark("imagesReady"); await frames(); __mark("resourcesSettled");\n  };');
inject('const count=Math.max(1,paginator.pages-2);', '__mark("firstLayoutStable"); const count=Math.max(1,paginator.pages-2);');
inject('for(let i=0;i<count;i++) {', '__mark("scanStart"); for(let i=0;i<count;i++) {');
inject('        // Absolute positioning', '        __mark("scanEnd");\n        // Absolute positioning');
inject('await state.select(0);', 'await state.select(0); __mark("ready");');
if (phaseDetail) {
 inject('const waitResources = async doc => {', 'const waitResources = async doc => { __mark("waitResourcesStart");');
 inject("paginator.addEventListener('load',e=>{", "paginator.addEventListener('load',e=>{ __mark('chapterLoadEvent');");
 const target='await paginator.goTo({index:0,anchor:()=>0});';
 if(originalEngine.split(target).length!==3)throw Error('Expected exactly two initial goTo calls');
 originalEngine=originalEngine.replaceAll(target,'{ const t=performance.now(); '+target+' (__timing.initialGoToMs ||= []).push(performance.now()-t); }');
}
const pickCases = [[0,0],[0,36],[1,11],[2,15],[3,22],[4,1]];
const options = {width:640,height:900,left:76,top:48,contentWidth:488,contentHeight:814,
  fontSize:20,lineHeight:1.6,paragraphGap:12,paper:'#ffffff',ink:'#222222',
  chapterUrl:'https://litetale-epub.invalid/chapter'};
const rows = [];
(async () => {
 const browser = await chromium.launch({headless:true,executablePath:process.env.PLAYWRIGHT_EXECUTABLE_PATH});
 try {
  for (const [bi,ci] of pickCases) for (const userFont of [false,true]) {
   // Keep the large custom font case representative rather than repeat it for
   // every book. Fixed pages do not use the custom reader font in production.
   if (userFont && bi!==1) continue;
   for (let run=0; run<(phaseDetail?1:5); run++) {
    const chapter=books[bi].chapters[ci];
    const page=await browser.newPage({viewport:{width:640,height:900}});
    const errors=[],blocked=[],assetRequests=[];
    page.on('pageerror',e=>errors.push(String(e)));
    await page.route('**/*',async route=>{
     const url=new URL(route.request().url());
     if(url.origin!=='https://litetale-epub.invalid'){blocked.push(url.href);return route.abort();}
     if(url.pathname==='/index') return route.fulfill({contentType:'text/html',body:'<!doctype html><meta name=viewport content="width=device-width,initial-scale=1"><script type=module src=/paginator.js></script><script src=/engine.js></script>'});
     if(url.pathname==='/engine.js') return route.fulfill({contentType:'text/javascript',body:originalEngine});
     let file;
     if(url.pathname==='/chapter')file=path.join(chapter.path,'chapter.html');
     else if(url.pathname.startsWith('/resource/'))file=path.join(chapter.path,path.basename(url.pathname));
     else if(url.pathname==='/reader-serif.ttf')file=path.resolve('lib/assets/fonts/LXGWNeoZhiSongPlus.ttf');
     else if(url.pathname==='/paginator.js')file=path.join(root,'shipped/epub_foliate_paginator.js');
     else if(url.pathname==='/user-font')file=path.resolve('build/qa/epub-css-engine/user-font.ttf');
     if(!file || !fs.existsSync(file)) {errors.push('missing resource '+url.pathname);return route.fulfill({status:404,body:''});}
     const data=fs.readFileSync(file),ext=path.extname(file);
     const mime=({'.html':'text/html','.js':'text/javascript','.ttf':'font/ttf','.otf':'font/otf','.jpg':'image/jpeg','.png':'image/png','.woff':'font/woff','.woff2':'font/woff2'})[ext]||'application/octet-stream';
     assetRequests.push({pathname:url.pathname,bytes:data.length});
     return route.fulfill({contentType:mime,body:data});
    });
    await page.goto('https://litetale-epub.invalid/index');
    await page.waitForFunction(()=>window.startEpub && customElements.get('foliate-paginator'));
    await page.evaluate(o=>startEpub(o),{...options,fixed:chapter.fixed,userFont});
    const data=await page.evaluate(()=>({timing:__timing,ready:EpubEngine.ready,error:EpubEngine.error,pages:EpubEngine.pages.length,textLength:EpubEngine.textLength,
      metadataBytes:new TextEncoder().encode(JSON.stringify({pages:EpubEngine.pages,text:EpubEngine.text,textLength:EpubEngine.textLength})).length,
      loadedFonts:[...(document.querySelector('foliate-paginator')?.getContents()[0]?.doc || document.querySelector('iframe').contentDocument).fonts].map(x=>({family:x.family,status:x.status}))}));
    const turnTimes=[];
    for(let step=0;step<Math.min(8,data.pages);step++) turnTimes.push(await page.evaluate(async i=>{const start=performance.now();await EpubEngine.select(i);return performance.now()-start;},step));
    if(run===0 && !phaseDetail) await page.screenshot({path:path.join(root,`sample-${bi}-${ci}-${userFont?'custom':'default'}.png`)});
    const row={book:bi,chapter:ci,userFont,run,fixed:chapter.fixed,...data,turnSelectMs:turnTimes,
      requestCount:assetRequests.length,resourceResponseBytes:assetRequests.reduce((s,x)=>s+x.bytes,0),errors,blocked};
    rows.push(row);
    console.log(JSON.stringify({book:bi,chapter:ci,userFont,run,pages:data.pages,ms:Math.round(data.timing.ready),scanMs:data.timing.scanEnd-data.timing.scanStart,errors}));
    await page.close();
   }
  }
  fs.writeFileSync(path.join(root,phaseDetail?'phase-detail-report.json':'browser-report.json'),JSON.stringify({created:new Date().toISOString(),browser:browser.version(),node:process.version,geometry:options,
    limits:'Desktop headless Edge, fresh browser context per run; OS cache unspecified. Sources only instrumented with timestamps. Start excludes bootstrap. Prepared chapter files, fonts and resources already projected to disk. Excludes ZIP/Dart/isolate/MethodChannel/native Android WebView creation/polling/PNG/Flutter decoding. This is not tablet TTFP or an inter-app benchmark.',
    artifact,instrumentedEngineSha256:crypto.createHash('sha256').update(originalEngine).digest('hex'),cases:rows},null,2));
  if(rows.some(x=>!x.ready||x.error||x.errors.length||x.blocked.length))process.exitCode=1;
 } finally {await browser.close();}
})().catch(e=>{console.error(e);process.exitCode=1;});
