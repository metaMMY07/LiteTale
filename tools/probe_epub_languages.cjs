// Offline browser regression for both Android EPUB document paths.
const {chromium} = require(process.env.PLAYWRIGHT_MODULE_PATH || 'playwright');
const assert = require('node:assert/strict');
const origin = 'https://litetale-epub.invalid';

async function run() {
  const browser = await chromium.launch({executablePath: process.env.PLAYWRIGHT_EXECUTABLE_PATH});
  try {
    for (const fixed of [true, false]) {
      for (const [language, declared, expected, prefix] of [
        ['en', '', 'en', 'Georgia'],
        ['zh', 'ja', 'ja', '"Noto Serif CJK JP"'],
        ['zh', '', 'zh', 'LiteTaleDefault'],
      ]) {
        const page = await browser.newPage({viewport: {width: 390, height: 844}});
        await page.route('**/*', route => {
          const url = new URL(route.request().url());
          if (url.origin !== origin) return route.abort();
          const scripts = {'/engine.js':'epub_page_engine.js','/paginator.js':'epub_foliate_paginator.js'};
          if (scripts[url.pathname]) return route.fulfill({
            contentType:'text/javascript', path:'lib/assets/' + scripts[url.pathname],
          });
          if (url.pathname === '/reader-serif.ttf') return route.fulfill({
            contentType:'font/ttf',path:'lib/assets/fonts/LXGWNeoZhiSongPlus.ttf',
          });
          const body = url.pathname === '/chapter'
            ? '<html lang="' + declared + '"><meta charset=utf-8><style>p{font-family:Publisher,serif}</style><body>English<p>“Hello”&nbsp;World 日本語 繁體中文</p></body></html>'
            : '<script type=module src=/paginator.js></script><script src=/engine.js></script>';
          return route.fulfill({contentType:'text/html',body});
        });
        await page.goto(origin+'/index');
        await page.evaluate(options=>window.startEpub(options), {
          fixed,language,width:390,height:844,left:16,top:20,contentWidth:358,contentHeight:800,
          fontSize:18,lineHeight:1.5,paragraphGap:12,paper:'#fff',ink:'#222',chapterUrl:origin+'/chapter',
        });
        assert.equal(await page.evaluate(()=>window.EpubEngine.error),null);
        const layout = await page.frames().find(f=>f.url()===origin+'/chapter').evaluate(()=>({
          language:document.documentElement.lang,
          body:getComputedStyle(document.body).fontFamily,
          para:getComputedStyle(document.querySelector('p')).fontFamily,
          text:document.querySelector('p').textContent,
        }));
        assert.equal(layout.language,expected);
        assert.ok(layout.body.startsWith(prefix),layout.body);
        assert.ok(layout.para.startsWith('Publisher, '+prefix),layout.para);
        assert.equal(layout.text,'“Hello”\u00a0World 日本語 繁體中文');
        console.log(fixed?'fixed':'paged',expected,layout.body);
        await page.close();
      }
    }
  } finally { await browser.close(); }
}
run().catch(error=>{console.error(error); process.exitCode=1;});
