# 文库8读取路径只读审查（0.1.16 排查）

日期：2026-10-07。工程：`D:/Projects/LiteTale`。本报告审查 0.1.15 工作区的实现，不宣称复现了用户设备上的站点故障；未联网、未访问账号、未修改生产文件。先阅读 AGENTS.md、0.1.14/0.1.15 交接与 0.1.15 发布说明，并检查 git status；现有改动保留。

## 结论

用户随后明确症状为“点书进去一直在加载界面”。因此本轮优先排查下面的无界等待；后面的错误恢复和身份校验问题仅记录，不建议同时扩大生产修改。根代理正在 0.1.15 模拟器上复现首页成功后打开《魔法少女育成计划》的流程。

### 当前优先：18 秒页面超时没有覆盖插件 Future 或排队时间（P1，源码确定，线上触发待确认）

`NovelInfoCubit.load()`（`lib/pages/novel/novel_info_cubit.dart:41–58`）发出 Loading 后，连续等待 novelInfo、novelReader、novelHistoryById，全部没有整体截止时间。只有 Future 返回或抛错才退出 Loading；与搜索页独立 135 秒超时不同。

浏览器有三处可能使这个等待无限延长：

1. `wenku8_browser.dart:155–158` 的 `_serial` 对前一项 `_queue` 的等待没有截止时间；上一请求如果悬挂，后续详情连 `_navigate` 都进不去。
2. `_navigate`（252–301）的 18 秒 deadline 在 `_idle(port)`、`port.loadUrl(target)` **返回之后**才创建。循环里的 `_pageState()` 又在 await executeScript（223），Future 自身没有上限。因此它并非完整请求的 18 秒上限。
3. 读取主体的 `port.currentUrl()` 和 `port.executeScript()`（329、368），以及 finally 调用的 `_idle`（382–383）都没有 Future 上限。`_idle` 的所谓 2 秒循环（522–534）同样在 loadUrl 返回之后才开始，且 currentUrl 可以悬挂。即使解析已成功，finally 卡住也不会把结果返回 UI。

本地可确定复现：实现 `Wenku8BrowserPort`，仅让目标页 executeScript 或 about:blank 的 loadUrl 返回一个永不完成的 Completer.future。调用 read() 后等过 pageTimeout；它仍未完成；再请求 read()/home() 也不会开始。现有 `test/wenku8_browser_test.dart` 的 fake port 已提供适合扩展的注入点。本审查未运行此新增测试，以上是控制流证明，不是设备断言。

最小修复方向：为每个插件操作和整个队列任务建立可回收的时限，超时后隔离/重建失效 renderer，避免仅在最外层 `.timeout()` 而后台旧任务继续操纵共享 WebView。为详情整体读取保底截止并提供重试。需要根代理的阶段诊断区分 queue 等待、idle、目标导航、DOM脚本和本地历史读取；记录阶段/耗时即可，不必读取任何会话或账号字段。

原生路径另有无界等待：`rust/src/lib.rs:49–54` 的 CLIENT builder 没有配置请求 timeout；`rust/src/wenku8/client.rs:430–444、1093–1129` 的资料/目录/正文请求没有单次 timeout。`rust/src/cache_manager.rs:205–224` 的 cache_first 持 IMAGE_LOCKS 分片锁跨网络 await，同一末尾字符的书号请求会共享该锁。若 browser_host 尚未启用，原生网络悬挂时根本无法触发备用。**但首页通过浏览器成功后会 enable(host)（browser.dart:316）；这种会话下详情应直接走浏览器，不能把原生问题直接认定为当前根因。**

搜索、详情和两个阅读器的主调用均已接入 `sources/source_api.dart`，没有发现这些页面仍直接调用旧 Rust 读取入口的问题。但存在可明确定位的恢复入口缺失、原生结果未校验以及落地页面身份校验遗漏。详情又同时依赖目录成功，因此用户看到“详情失败”并不能确定出错的是详情 HTML。下述条件复现路径来自源码推导，本次没有执行测试或设备视觉验收。

### 1. 原生 HTTP 200 异常页面/解析错误不能可靠触发浏览器备用（P1，条件明确）

- `lib/services/wenku8_browser.dart:161–171` 仅在原生抛错且 `shouldUseWenku8WebViewFallback` 返回真时调用浏览器；原生返回结果完全不校验。
- `lib/utils/wenku8_network_error.dart:7–36` 的字符串名单不含 `Failed to find table`、`Failed to find title`、`Failed to find #content in chapter page`。
- `rust/src/wenku8/client.rs:866–909` 列表依旧要求封面链接有 `title` 属性；WebView 的 `lib/utils/wenku8_read_dom.dart:357–370` 已允许在同书号标题链接取书名。两套解析器的容错能力不一致。
- 原生搜索在 `client.rs:1746–1775` 跟随响应后直接使用列表解析，未处理浏览器实现已明确支持的精确单本跳转。`parse_page_stats`（910–929）缺少分页元素时返回 `(0,0)`；`parse_tag_page`（932 起）可返回空记录的成功结果。因此在浏览器模式未启用时，HTTP 200 详情页/验证页可能被当作空搜索，而不触发备用。
- 原生目录缺表报 `Failed to find table`（1042）；正文缺根节点报 `Failed to find #content in chapter page`（1138）。这些错误会原样落到页面。

复现方式：使用未启用 browser_host 的隔离会话，原生请求分别返回 `(currentPage:0,maxPage:0,records:[])` 或抛出上述解析错误，确认 browserRequest 调用次数仍为 0。另将已有目录/正文正常 fixture 替换成 HTTP 200 无目标内容页面；不需要真实账号。是否正好发生在用户设备上，要以根代理联网证据判断。应对读取结果做有界有效性判断，并为可识别的原生解析失败接入同源备用，不能把所有业务错误无条件重试。

### 2. 搜索/详情/正文缺少站点验证恢复入口（P1，可由源码确认）

- 首页已有入口：`lib/pages/home/recommend_page.dart:32–75`。
- 搜索 `lib/pages/search_page.dart:154–190` 把异常转换为字符串，仅提供同一请求重试。
- 详情 `lib/pages/novel/novel_info_cubit.dart:56–58` 只识别 ShelfSignInRequired；`novel_info_page.dart:167–196` 文库8错误最终只渲染 Text，甚至没有原地重试按钮。
- 正文 `reader_page.dart:103–116`、`html_reader_page.dart:404–423` 仅提供重试。
- 浏览器在 `wenku8_browser.dart:300` 抛站点验证异常，隐藏 WebView 在 `wenku8_browser_host.dart:39–45` 为 Offstage + IgnorePointer；不能由用户直接操作验证。读取结束又清空页面（browser.dart:382–383）。

复现方式：给页面相应读取请求注入 `Wenku8SiteVerificationRequired`，结果只剩提示/重试，没有打开验证并返回后重试的操作。用户即使首页可用，某一内部页面触发挑战后，也没有该页的恢复流程。建议复用现有可见验证页，并保留原搜索/书籍/章节目标。

### 3. 详情与目录强耦合扩大失败面（P2，确定行为）

`source_api.dart:165–180` 的 detail() 串行请求资料、目录，任一步失败都不返回资料。`source_api.dart:240–247` 的 novelInfo() 调用该复合方法后才写缓存；`NovelInfoCubit.load()`（44–45）随后再取缓存目录。因此“点书封面后详情加载失败”也可能是目录 URL 或目录解析失败，不应只核对 `/book/<aid>.htm`。

复现方式：资料正常、目录请求抛错，novelInfo() 整体抛错，资料未进入 Loaded 状态。最低限度应在诊断中区分资料/目录阶段；若拆分 UI，则可先显示资料，再呈现目录错误与重试。

### 4. 落地页身份未与原请求完整绑定（P2，确定校验遗漏）

- `wenku8_browser.dart:323–376` 解析时只传 kind/aid/loadedUrl，未传预期 cid 或列表查询。
- `wenku8_read_dom.dart:741–748` 正文落地仅验证书号和目录分组，不验证章节号。请求 `/novel/0/101/111.htm` 若同源跳到 `/novel/0/101/222.htm`，返回正文会被当作 111 的内容。`reader_cubit.dart:82–90` 随后按请求 cid 缓存；标题、进度可与正文错位。
- 列表校验（755–796）只验证落地参数的合法格式，不比较其 searchkey/searchtype/page 与请求。请求 A 跳转到合法 B 搜索页仍可接纳结果。精确单本搜索的特殊例外有独立校验，不应因此允许一般列表换查询。

复现方式：扩展已有 `test/wenku8_browser_test.dart` 的 `_FakeBrowserPort.redirects`，分别注入同书不同 cid、不同合法搜索查询的落地 URL及相应合法 payload。预期应拒绝，目前校验条件允许。修复应绑定预期页面身份，同时保留已验证的单本搜索例外；不能放宽 host。

## 需要线上证据才能判断的点

- 搜索是否被站点限频、是否发生 200 错误页、是否换了书目 DOM、用户配置 host 与实际重定向是否一致。本审查不把任何一种猜测写成当前根因。
- `wenku8_read_dom.dart:196–218` 详情仍依赖表格/行/列/跨度位置；列表依赖 `table.grid`。只有实际页面与 fixture 对比才能判断近期结构变更。
- `wenku8_browser.dart:265–296` 18 秒循环仅在各 WebView Future 正常结束时有效；loadUrl/executeScript/currentUrl 本身未设置 timeout。插件 Future 若不返回，串行队列会被阻塞。此为潜在健壮性风险，本次无插件挂起证据。
- `wenku_webview.dart:20–56` Windows 分支没有使用 allowMainFrameNavigation；移动分支有阻断。最终读取仍同源校验，但 Windows 不具备同样的导航前阻断。与当前 Android 报障的关联未知。

## 验证边界

仅完成代码审查与文档产物；没有运行 Flutter/Rust 测试、没有在线请求、没有新增截图或桥复核。ask_dsh 当前未提供可调用工具，没有伪造 DSH 报告。根代理负责本轮在线复现和最终结论。
