# Bili mobile verification final review

## Scope and result

Read-only review of `lib/services/bili_browser.dart`, `lib/utils/bili_site_dom.dart`, `lib/widgets/bili_recovery_button.dart`, `lib/widgets/bili_verification_page.dart`, and the focused tests `test/bili_browser_test.dart`, `test/bili_verification_session_test.dart`, and `test/bili_recovery_button_test.dart`. No tests, builds, network requests, or device actions were run. I found no path that accepts an unfinished challenge, a different book/chapter, or a hard-denied page as a successful recovery. I found one narrow, non-bypass UI race described below.

## Request and adoption checks

`chapter()` constructs its initial URL on `https://www.bilinovel.net` and rejects a chapter ID whose embedded book ID differs from the requested book (`bili_browser.dart:644-651`). It checks every fetched page against the exact requested HTTPS origin, path, and query (`:122-130`, `:664-669`). A continuation must stay on that origin, have no query, and match the same book and chapter prefix; the loop also has a page-count, cycle, and accumulated-size limit (`:652-689`). The chapter path does not enable desktop mode.

Visible-page adoption checks active Bili source, the captured source revision, same-host navigation, exact requested path and query, and rejects `accessDenied`, `contentIncomplete`, an error, or `ready != true` before persisting anything (`bili_browser.dart:161-190`). Chapter adoption additionally requires non-empty content and a same-origin, same-chapter continuation (`:192-210`). Session persistence is bounded to five seconds; the snapshot is inserted only after persistence succeeds and the current source/revision is rechecked (`:217-239`). The in-memory cache remains bounded by TTL, eight entries, and two MiB (`:132-150`, `:219-237`).

The hard-denial marker becomes `BiliSiteAccessDenied` before normal readiness handling (`bili_browser.dart:429-433`). The document fallback catches only `BiliSiteVerificationRequired` and only for the observed mobile catalogue entry (`:500-514`), so a hard denial cannot silently switch hosts. The focused tests cover this distinction and the same-chapter pagination boundary (`test/bili_browser_test.dart:225-259`, `test/bili_verification_session_test.dart:90-103`, `:147-185`, `:287-298`).

## DOM markers and reading requirement

The access guard looks for a block headline inside `#cf-error-details`, or the specific `Attention Required` title when no interactive challenge is present; interactive challenge selectors are handled separately (`bili_site_dom.dart:23-42`). It does not classify page prose by searching for words such as “blocked” or a domain name. The chapter-completion failure check is restricted to the end of the selected chapter container and a specific “内容加载失败，请刷新/重新整理” notice (`:150-160`). A detected incomplete notice remains pending only within the configured grace and operation budget; it then raises a typed request with `contentRequired: true` (`bili_browser.dart:398-475`).

The UI asks the reader to fulfill the site's own reading requirement and adopts only the resulting visible chapter text (`bili_verification_page.dart:209-235`, `:120-137`). I found no code that marks an ad or reading requirement complete, removes ads, or manufactures a successful status. The evidence in this review does not establish any actual main-frame navigation to `dns01.org`; text shown by a remote block page is not used as navigation evidence.

## Verification UI and remaining race

The recovery button is shown only for a typed verification request on the Bili source; a hard denial is not offered as recoverable (`bili_recovery_button.dart:43-49`, `:77-87`). It captures source and revision and requires both to remain unchanged, plus the same request object, before calling the recovery callback (`:51-64`). Its tests cover cancellation, source/revision changes, request replacement, hard denial, and double taps (`test/bili_recovery_button_test.dart:67-113`, `:139-255`).

The verification page bounds initialization, page loading, inspection, confirmation, and session persistence (`bili_verification_page.dart:32-67`, `:70-85`, `:88-123`; `bili_browser.dart:217`). It rechecks access state on page completion and again uses `adoptVisiblePage` as the success gate. Cookies are passed to platform persistence; this review did not inspect or export cookie values.

There is a narrow status race: the verification page's `onLoaded` callback carries no completed URL (`bili_verification_page.dart:37-47`), and `_inspectAccess()` records the current navigation counter only when that callback runs (`:88-108`). If a queued page-finished callback from before a refresh is delivered after `_openTarget()` increments `_navigation`, its inspection can be treated as belonging to the new navigation and can temporarily set or clear `_blocked`. This can leave the button temporarily disabled or enabled based on a stale completion event. It does not create a successful-adoption path: pressing confirm independently probes the current document, and `adoptVisiblePage` still requires the exact requested URL and valid content. The smallest hardening is to correlate page-finished inspection with the active load/document (including its URL or a load token) and keep confirmation disabled until that inspection matches the current navigation. No corresponding visible-page lifecycle test was present in the three focused test files reviewed.

## 桥复核

复核对象限于本轮指定的 Bili 服务、DOM 探针、恢复按钮、可见验证页及三个聚焦测试文件；只读完成，未改源码，也未执行测试、构建、联网或设备操作。确认请求接受边界、硬拒绝分流和缓存写入顺序均有源码保护；报告中的旧 `onLoaded` 事件竞态只影响验证页临时状态，不允许跨书、跨章或未完成页面进入成功快照。未独立复核主代理报告的 Android 正文 hash、428 项测试及构建结果；这些设备行为和结果仍以主代理实际验收记录为准。
