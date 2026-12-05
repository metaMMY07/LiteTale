# Wenku8 homepage DOM extraction repair (0.1.12)

## Interface

The WebView JavaScript now returns only this JSON contract:

```json
{
  "url": "https://www.wenku8.net/",
  "challenge": false,
  "blocks": [
    {
      "title": "本周推荐",
      "covers": [
        {
          "title": "书名",
          "image": "https://img.wenku8.com/...jpg",
          "detailUrl": "https://www.wenku8.net/book/12345.htm",
          "aid": "12345"
        }
      ]
    }
  ]
}
```

The extractor scans recommendation sections under `#centers` and `div.main` without ordinal `skip`/`take` assumptions. It pairs book image links with the nearest usable book card and supports nested divs, tables, a single book link, same-book title links, `title`/`alt`/link text, and lazy image attributes. It skips empty sections, invalid IDs, unrelated or external book links, unsupported image hosts, missing names or images, explicit ad/announcement sections, and cards that contain account form controls. A rejected card does not invalidate neighboring valid books.

The WebView result parser accepts only the selected HTTPS `wenku8.net` host, the `/` or `/index.php` home path, and an empty query or the existing single `charset=gbk` query. It rejects redirects, login paths, foreign hosts, changed ports, fragments, and challenge pages. Book paths must be same-host `/book/<digits>.htm`; same-host HTTP book URLs are normalized to HTTPS. HTTP cover URLs on Wenku8 image domains are normalized to HTTPS. Image requests are not made during extraction, so an image load failure does not change whether a book is parsed.

`parseWenku8HomeIndexHtml(String)` remains available for local HTML fixtures. The WebView interface does not serialize page HTML, form contents, account controls, body text, or cookies. The result is bounded to 128 blocks, 100 covers per block, 500 covers total, 240 characters per title, 2,048 characters per URL, and 256 KiB of recognized payload text.

## Verification

Run with the configured Flutter SDK and pub cache:

```powershell
$env:PUB_CACHE = 'D:\CodexToolchains\pub-cache'
& 'D:\CodexToolchains\flutter-3.29.3\flutter\bin\flutter.bat' test test/wenku8_home_dom_test.dart
& 'D:\CodexToolchains\flutter-3.29.3\flutter\bin\flutter.bat' analyze lib/utils/wenku8_home_dom.dart test/wenku8_home_dom_test.dart
```

Results on 2026-10-03:

- `flutter test test/wenku8_home_dom_test.dart`: **7 tests passed**. This includes the actual generated JavaScript evaluated in Playwright against the old and modern fixture DOMs, plus challenge and foreign-origin cases. The harness used the installed global Playwright module with local Microsoft Edge; it intercepted document requests and did not contact Wenku8 or fetch cover images.
- `flutter analyze lib/utils/wenku8_home_dom.dart test/wenku8_home_dom_test.dart`: **No issues found**.
- Full test-suite and Android build results are owned by the root integration agent and are not claimed here.

Full command output is saved in [the target-test log](../build/wenku8-dom-repair-tests.log) and [the analyzer log](../build/wenku8-dom-repair-analyze.log). The Playwright harness is [wenku8_home_dom_playwright_harness.cjs](../test/scripts/wenku8_home_dom_playwright_harness.cjs); systems without a Playwright module or installed Chromium-compatible browser skip only that optional integration test. Set `PLAYWRIGHT_MODULE_PATH` and `PLAYWRIGHT_EXECUTABLE_PATH` to run it elsewhere.

## Limits

The fixtures are static compatibility cases. No public Wenku8 page, user login, cookie, emulator, or device was used, so these results do not demonstrate that the live site is currently reachable or that a Cloudflare challenge has cleared. A redesign that removes the homepage `#centers`/`div.main` recommendation roots or the book URL pattern will produce no usable books and be rejected safely.
