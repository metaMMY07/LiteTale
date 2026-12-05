# Wenku8 same-origin read DOM handoff 0.1.14

This change adds a synchronous WebView DOM extractor for read-only Wenku8 book pages. It maps the compact result to the existing `NovelInfo`, `Volume`/`Chapter`, `TagGroup`, and `PageStatsNovelCover` FRB models. The extractor returns no page HTML, cookies, forms, login controls, or account-region data. The synopsis is limited to the selected description span and keeps only basic formatting tags.

`wenku8ReadDomExtractionScript(apiHost, kind:, aid:)` supports `detail`, `reader`, `chapter`, `tags`, and `list`. Its result envelope is `{url, kind, aid, challenge, data}`. The matching `parseWenku8ReadWebViewResult(result, apiHost:, loadedUrl:, kind:, aid:)` verifies the selected HTTPS Wenku8 host, the exact loaded URL, the route for that kind, and the requested book ID before mapping any fields. Unknown envelope or data keys, redirects, CF/login pages, empty results, malformed image markers, and oversized values raise `FormatException`.

Allowed page routes are:

- Detail: `/book/{aid}.htm` or `/modules/article/articleinfo.php?id={aid}`.
- Reader: `/novel/{aid ~/ 1000}/{aid}/index.htm` or `/modules/article/reader.php?aid={aid}`. The final direct index URL is accepted after the reader endpoint redirects.
- Chapter: `/novel/{aid ~/ 1000}/{aid}/{cid}.htm`.
- Tags: `/modules/article/tags.php`.
- Lists: the existing tag-page, toplist, articlelist, and search routes under `/modules/article/` with their expected parameters. Search/tag values remain raw percent-encoded legacy GBK bytes for validation; they are not decoded as UTF-8.

The DOM selectors follow `Wenku8Client::parse_novel_info`, `parse_reader`, `parse_chapter_content`, `parse_tags`, and `parse_tag_page`. Reader volumes and chapters remain in document order and every chapter must carry the requested `aid`. Chapter text comes only from `#content`; `ul` watermark blocks and script, navigation, login, ad, and error nodes are skipped. Images keep their source hostname, use HTTPS, and retain the existing `<!--image-->URL<!--image-->` reader marker. Detail/list cover images are restricted to Wenku8 image domains.

Parser limits are 512 KiB for a serialized result, 384 KiB for chapter text, 48 KiB for a synopsis, 200 volumes, 10,000 chapters, 128 tag groups, and 500 list records. A page with no usable books, groups, volumes, chapters, detail fields, or chapter text is an error rather than a successful empty result.

## Verification

Ran `flutter test --no-pub test/wenku8_read_dom_test.dart` with the configured Flutter 3.29.3 toolchain and `PUB_CACHE=D:/CodexToolchains/pub-cache`. The run passed 10 tests. This includes an actual Playwright execution of all five extractors (plus a second detail-prefix fixture and GBK search URL) in Edge against local HTML fixtures. The Playwright route fulfills each request from the local fixture, so the run makes no Wenku8 network request. Pure Dart cases cover foreign origins, redirect mismatch, wrong book IDs, CF/login results, chapter order and book binding, image URL safety, empty pages, size limits, and GBK percent-encoded query parameters.

This verifies fixtures and the DOM/result contract. It does not verify live Wenku8 page markup, real account state, transport orchestration, or UI wiring. Pages whose relevant structure differs from the current Wenku8 selectors will fail closed and need a fixture-backed selector update.

## Root integration update, 2026-10-03

The report above preserves the initial isolated implementation. During integration, real Android WebView book-list pages had image anchors without a `title` attribute. The list extractor now pairs each cover with a same-aid `<b>/<strong>` title link within that exact card. Matching is fixture-backed; an unrelated card title is never borrowed.

An empty validated search may return `emptyReason: no_results` only for explicit no-result text or an empty first grid row, 1/1 pagination, no image, and no valid book link. Pager links are allowed. Unknown empty pages still fail. An exact single-book search redirect is converted by the browser service only after raw query validation and strict same-origin detail validation.

The final Flutter suite executed 229 tests successfully and skipped two optional shelf live tests. Edge fixture execution was enabled and all external subresources were aborted. Final Android book-reading coverage, screenshots, and artifact hashes are recorded in [device checks](qa/0.1.14/device-checks.md) and [release notes](releases/0.1.14.md); those later checks, rather than this initial fixture report, establish the tested online scope.
