# Bili 浏览器整合只读复核

日期：2026-10-14  
工作目录：`D:/Projects/LiteTale`  
范围：只读审阅指定实现、相关测试和已保存的 Android 段落几何证据。没有联网、运行测试、读取 Cookie/章节正文或修改生产与测试代码；仅新增本报告。

## 结论

发现一处有实际影响的生命周期风险：搜索第 2 页及之后加载新 URL 后，没有确认脚本读到的是目标页，可能把前一页仍留在 WebView 中的 DOM 当成新页成功返回。桌面 UA 切换/目录回退和正文几何过滤没有发现同等级的错误；Wenku8 与 Bili 使用各自的 `WenkuWebView` 实例，当前调用中未见桌面模式串入 Wenku8。

## 需要主代理处理的搜索分页竞态

在 `lib/services/bili_browser.dart` 的 `search` 中，页码大于 1 时取 `_searchPages[query]?[page]` 并 `await load('$next')`，随后直接调用 `_poll(js, biliSearchProbeScript, clock)`（306–311 行），没有为目标 URL 设置 `accepts` 条件。该 probe 只需在 `/S6/` 或 `/search.html` 上找到书卡就报告 `ready=true`（`lib/utils/bili_site_dom.dart` 73–76、94–114 行）。`WenkuWebView.loadUrl` 使用 `WebViewController.loadRequest` 发起导航，但调用处没有等待 `onPageFinished` 来确认新页已提交。若紧接着执行 probe 时旧页仍在当前 WebView 中，旧页书卡会通过 `ready` 检查，前页 next 链接还可能被记录成更后页链接。

新加的“旧文档等待导航”测试覆盖了目录读取（`test/bili_browser_test.dart` 81–90 行），但假 Port 的 `loadUrl` 会立即把 `current` 改成目标地址（236–239 行）。页 2 搜索测试也同样立即切换，未覆盖旧搜索页 DOM 在 GET 导航提交前被读取的情况。建议主代理为分页读取增加目标页 URL/查询参数匹配，并在假 Port 中延迟导航或让旧页面短暂保持可读来覆盖该竞态。本次未改代码、未运行测试。

## 模式隔离、回退与正文筛选

每个 `_operation` 在执行实际工作前调用 `setDesktopSite(false)`（`bili_browser.dart:147–160`）；章节操作再切换为桌面 UA，并加载 `www.linovelib.com` 规范章节 URL（364–379 行）。操作结束清空页面；下个操作再次从移动 UA 开始。移动目录回退仅在错误明确含“验证”、来源为 `bilinovel.net` 且路径为 `/catalog` 时触发；回退后接受条件同时要求原路径和桌面站 host（230–271 行），避免把仍显示的移动验证页当目录。

模式状态保存在各 `WenkuWebView` 实例内。Bili host 唯一显式传入 `normalBrowserUserAgent: true`（`bili_browser_host.dart:68–81`）；`CfBookshelfLoader`、`CfActionLoader`、`Wenku8VerificationPage` 和 `Wenku8BrowserHost` 都各自创建 `WenkuWebView`，其初始化参数默认 false。`setDesktopSite` 只在同一实例已捕获 Android 普通 UA 时修改它（`wenku_webview.dart:58–68、104–115`）。因此审阅范围内没有发现 Bili 桌面 UA 污染 Wenku8 的共享状态问题。iOS 不设置 `_normalMobileAgent`，桌面切换方法会无操作；本轮没有 iOS 页面行为证据，故不把它列为已验证问题。

正文探针目前只对 `p` 节点应用“computed position 为 absolute 且 `getBoundingClientRect` 宽、高都为 0”的过滤（`bili_site_dom.dart:133–145`）；没有对所有 absolute 节点一刀切，也没有按文本去重或排序。提供的 `android-paragraph-styles.json` 中，已记录的重复 `p` 正常显示、可见、透明度和颜色正常，但样本是 absolute 且几何宽高为 0；直接桌面阅读器对照记录 Re 为 46 个 DOM 段、26 个绘制/提取段、提取后 0 个重复组，SeaBed 为 122 个 DOM 段、102 个绘制/提取段、保留 1 个原文重复组，两者绘制顺序均单调。该选择器与记录的差异相符；本轮没有发现会误删正常可见段落或改乱顺序的规则。

新增测试（`test/bili_browser_test.dart:138–160`）检查章节操作桌面模式、后续目录重置移动模式，以及移动目录验证后只回退一次到桌面目录。假 Port 只记录模式布尔值和 URL，不能代替 Android WebView 的实际 UA/导航行为验证；按任务要求本次未重跑既有测试或模拟器。

## 桥复核与未测

只读复核了 `lib/services/bili_browser.dart`、`lib/widgets/bili_browser_host.dart`、`lib/widgets/wenku_webview.dart`、`lib/utils/bili_site_dom.dart`、`test/bili_browser_test.dart`、`build/bili-site-2026-10/android-paragraph-styles.json` 与 `build/bili-site-2026-10/android-desktop-reader-geometry-direct.json`，并检查了 `WenkuWebView` 的生产调用点。没有重复网络调查，也没有读取正文文本。

未测 Android 实机上的搜索分页延迟竞态、iOS 桌面 UA 行为、浏览器真实主框架跳转时序，以及本轮指定文件之外的 DOM/服务集成。报告范围外的问题不据此推断。

## 搜索分页竞态修复复核（追加）

本段复核更新上方初审结论：搜索旧 DOM 风险现已由 `requestedPage` / `accepts` 检查处理。复核了该逻辑（`lib/services/bili_browser.dart:284–331`）及测试 `search pagination waits for its committed URL and next link`（`test/bili_browser_test.dart:66–105`）。旧页面成功响应和旧页面错误响应都会先经过 `accepts`；因为它们的 query 与请求页不符，`_poll` 会延迟继续，不会把旧结果作为成功页，也不会提前抛出旧页面的 `error`。只有目标 path 与目标查询参数都匹配后，`_poll` 才继续处理 `ready` 和 `error`。导航返回 URL 还要先通过 `_poll` 的 allowlist 校验。

匹配逻辑使用 `queryParametersAll`，要求 distinct 参数键数相等，并逐键比较完整值列表；这会拒绝缺失、多余或值不同的 query 项，同时允许不同参数键的顺序变化。测试用 page 1 的成功旧 DOM、page 1 的错误旧 DOM，随后提供参数顺序不同的 page 2 URL；它断言返回的是新页结果，并确认 page 3 URL 只来自这份 page 2 响应的 `next` 链接。测试正向覆盖了目标 path，但没有单独加入“不同 path、相同 query”的负向响应；路径拒绝由实现中的 `actual.path == expected.path` 明确执行。既有原生第一页 POST 测试仍检查搜索表单被提交和单本重定向（`test/bili_browser_test.dart:22–30`）；`requestedPage` 仅在 page > 1 时设置，因此第一页仍走原先路径。DOM probe 的 POST pending guard 也仍保留（`lib/utils/bili_site_dom.dart:11–19、73–76`）。

就指定验收项而言，目标 path 与完整 query 的实现逻辑符合要求，旧 URL 成功/错误、参数顺序变化、page 2 的真实 next 链接和原生第一页 POST 均有测试覆盖；没有发现旧 DOM 竞态仍可通过成功或错误分支泄漏。唯一未单独覆盖的是错误 path 但相同 query 的负向用例。复核是静态只读，未运行测试。桥复核文件：`lib/services/bili_browser.dart`、`lib/utils/bili_site_dom.dart`、`test/bili_browser_test.dart`；未联网或读取 Cookie/账号。
