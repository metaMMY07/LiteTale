# Bili 移动阅读器代码复核

## 结论

章节请求目前被固定到 `www.linovelib.com` 桌面阅读页。改为用户指定的 `www.bilinovel.net` 普通移动阅读器，入口改动集中在 `BiliBrowserSession.chapter()`；但需要同时把可见验证请求、分页同源校验和测试夹具改成移动主机，否则可能验证/缓存另一主机的同路径页面。

目前挑战探针把 `Attention Required` 标题和 `#cf-error-details` 与可交互挑战一并标成 `BiliSiteVerificationRequired`。截图所述硬封锁会落入“打开原站验证”流程，虽然页面没有可完成的 challenge 控件。应将交互挑战、明确拒绝访问、普通正文/未就绪分为不同状态；不从正文或全页关键词推断挑战。

## 固定桌面主机的位置

- [bili_browser.dart](D:/Projects/LiteTale/lib/services/bili_browser.dart:584) 的 `chapter()` 在第 596 行无条件执行 `await mode(true)`，第 597–599 行组装 `https://www.linovelib.com/novel/<nid>/<cid>.html`。
- 同一方法第 611–613 行把验证 target 设为该桌面 URI、`desktopSite: true`，并仅按 `path` 接受返回页。后续分页第 627–633 行只检查 allowlist 与同书/同章分页 path，不检查 origin。
- [bili_site_source.dart](D:/Projects/LiteTale/lib/sources/bili_site_source.dart:347) 只验证 `bili:<nid>` 与 `bili:<nid>:<cid>` 书章归属，再调用注入的 `_chapterLoader(bookId, chapterId)`；主机选择在 browser session，不在 source 的 ID 映射中。现有 `bili:<nid>` / `bili:<nid>:<cid>` 可保持不变。

最小入口修改建议：章节起始 URI 改为 `https://www.bilinovel.net/novel/<nid>/<cid>.html`，去掉章节操作中的 `mode(true)`，验证异常传 `desktopSite: false`。`_operation` 已在每个操作开始调用 `setDesktopSite(false)`，所以不需要再加一次模式切换。详情目录的桌面回退仍只用于目录，不要借此把章节再次切到桌面站。

## 移动章节的完整性约束

- **同书/同章与分页：** `biliChapterProbeScript`（[bili_site_dom.dart](D:/Projects/LiteTale/lib/utils/bili_site_dom.dart:125)）从当前页取同 origin 的“下一页”，并要求路径是 `/novel/<同nid>/<同cid>_<page>.html`。Dart 章节循环也要求同书同章、检测 URL 循环并限制最多 8 页（[bili_browser.dart](D:/Projects/LiteTale/lib/services/bili_browser.dart:620) 附近）。迁移时保留这些检查，且在 Dart 层把 `accepts` 和最终 URI 的核验补成 **origin + path + query** 匹配当前 `uri`；分页 `next` 也必须与当前 URI 同 origin，不能只依赖 JS 已筛过链接。`allowsNavigation()` 接受四个本站主机，因此单用 allowlist 允许移动页意外落到桌面主机。
- **就绪和内容失败：** 当前章节脚本先处理 challenge，再等待 `document.readyState`，随后提取 `#TextContent` 或 `#acontent`，只在抽取文本非空时置 `ready`（第 134、183 行）。`_poll` 会轮询尚未 ready 的页面到操作预算结束；空根节点/无正文应仍是普通加载失败，不能变成可见验证异常。移动 HTML 如果延迟插入 `#acontent`，应继续由有界轮询等待；预算结束时给普通“章节内容未加载”错误。真实移动正文选择器和分页链接仍需主代理在设备上核验，本任务未联网或操作设备。
- **验证快照：** 章节缓存键含实际 host（[bili_browser.dart](D:/Projects/LiteTale/lib/services/bili_browser.dart:107)），所以桌面章节快照不会自动命中移动章节，是安全的。可见页接纳会核对 target 的 host/path/query、书章 path、正文非空和 source revision，再持久化并缓存（第 131–190 行）。迁移后的验证请求必须 target 到移动章 URL，且 `desktopSite:false`；缓存只接收该移动 origin 的目标页。`adoptVisiblePage()` 对 `next` 目前只验证 allowlist 与同书/同章路径，仍应加同 origin 校验，避免同一快照下一页切换主机。
- **验证 UI：** [bili_verification_page.dart](D:/Projects/LiteTale/lib/widgets/bili_verification_page.dart:34) 使用正常浏览器 UA、平台 Cookie 存储和 `request.desktopSite`，主框架导航严格限制在请求 host（第 38–42 行）；确认时执行对应 probe，并且只有 `adoptVisiblePage` 成功才 `pop(true)`（第 81–105 行）。移动迁移只需沿用相同策略并传移动 target/`desktopSite:false`。硬封锁必须不能通过确认按钮写快照或返回成功；应显示明确不可完成的拒绝访问提示、隐藏/禁用“验证完成并继续阅读”，让恢复按钮不把硬封锁当作待用户完成的 challenge。

## 硬封锁与可交互 challenge 的判定

当前 [bili_site_dom.dart](D:/Projects/LiteTale/lib/utils/bili_site_dom.dart:23) 的首页/文档/章节探针都把 `Attention Required` 标题及 `#cf-error-details` 与 `#challenge-form`、`#challenge-running` 一起设为 `verificationRequired`（章节约 127–131 行）；`_poll` 据此抛 `BiliSiteVerificationRequired`（[bili_browser.dart](D:/Projects/LiteTale/lib/services/bili_browser.dart:382) 附近）。截图描述的拒绝访问页若含该标题或错误容器，就会提供用户可见验证入口，但它没有可操作的验证控件。

建议探针返回三态：`interactiveChallenge`、`blocked`、`normal/loading`。只有存在实际挑战 DOM/控件（例如观察到的 challenge form/running 节点或挑战 widget/iframe）且没有明确拒绝访问结构时，才发出 `BiliSiteVerificationRequired`。拒绝状态应依据实际 403 页的错误面板/错误代码结构识别；若结合面板文本，应只读该明确错误容器，并要求其访问拒绝结构，而不是搜索 `document.body.innerText`。未取得截图对应 DOM，不能断言该页具体子选择器，需由主代理对现有截图对应页面结构做一次本地 WebView DOM 检视后确定 selector。若结构不明确，按普通不可用错误处理，不能显示可人工完成的验证成功流程。

章节探针当前只读 `document.title` 与 challenge/error 选择器，不扫正文内容，因此章节正文里的 “Attention Required” 字样不会被此探针直接误报。搜索探针则检查 `document.title + body.slice(0,500)`（约第 82 行）；不要把这种正文关键词扫描复制到移动章节判定中。`BiliBrowserPort` 只暴露 URL/脚本/模式调用，没有 HTTP status，现有测试也没有 403 response/错误 DOM 的结构样本；仅凭当前代码无法区分实际 403 和可交互 challenge。

## 现有回归测试需对齐的点

- [bili_browser_test.dart](D:/Projects/LiteTale/test/bili_browser_test.dart:185) 已测试同书同章多页与拒绝下一章，但夹具的下一页写死 `www.linovelib.com`（第 188 行）。切到移动后改成 `www.bilinovel.net`，并增加同 path 的跨 host next 必须拒绝。
- 同测试第 213–222 行明确断言“native desktop reader”，章节 URL 与 modes `[false, true, false]`。这项断言应改为移动 URL、章节保持移动模式，后续详情目录仍恢复其需要的模式。
- [bili_verification_session_test.dart](D:/Projects/LiteTale/test/bili_verification_session_test.dart:34) 的 request helper 固定桌面 host 和 `desktopSite:true`；第 52–62 行及第 121–139 行也用桌面章节。添加移动章节 request（`www.bilinovel.net`、`desktopSite:false`），核验验证后同一章可交接、跨 host 的同章分页被拒绝、错误 target/空正文/ready=false 不写缓存。
- 当前“hard challenge”单测只注入 `verificationRequired:true` 的 map；没有 Cloudflare 硬封锁结构、可交互控件结构或正文中出现挑战词的样本。新增互不混淆的结构样本：challenge 控件存在应触发可见验证；错误面板明确拒绝访问且没有 challenge 控件应触发非恢复型错误；正常 `#acontent` 正文仅含挑战词应仍按正文读取。现有测试没有运行，本报告只核对源码与测试内容。

## 桥复核

桥复核：本报告基于本地 `lib/services/bili_browser.dart`、`lib/utils/bili_site_dom.dart`、`lib/sources/bili_site_source.dart`、`test/bili_browser_test.dart`、`test/bili_verification_session_test.dart` 与验证页源码静态检查。没有联网、运行测试/构建/模拟器命令或访问账号/Cookie/令牌。截图只作为用户提供的现象描述；未从设备读取页面 DOM 或 HTTP 状态。主代理负责移动章节真实 DOM、硬封锁结构、运行时分页与视觉验收。
