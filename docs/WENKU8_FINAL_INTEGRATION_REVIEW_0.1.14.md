# 文库8最终集成风险复核（0.1.14）

## 结论

本次搜索列表提取、空结果识别和单本重定向转换中，未发现足以阻断 Android 交付的缺陷。标题现在按封面对应的书号从同一卡片区域匹配，列表输出仍通过同源 URL、书号、字段长度和记录数检查。空搜索结果有窄条件，未知空页会继续报错；搜索重定向只有严格的同源 `/book/<数字>.htm` 才走详情解析。

此前会话复核提出的两个状态风险，在当前代码中已有保护：登录标记前要求 `ready == true`（`lib/services/wenku8_browser.dart:458-461`），确认已有会话被重定向到登录页时会清标记并发出 session invalidation（`284-289`）；AuthCubit 订阅该事件并重查登录状态（`lib/pages/auth_cubit.dart:81-89,99-119`）。相应 fake 测试覆盖了未就绪不保存和标记失效事件（`test/wenku8_browser_test.dart:192-267`）。本轮没有运行测试或构建。

## 分支复核

- **标题与封面关联：** `lib/utils/wenku8_read_dom.dart:347-374` 先从封面链接抽取并校验 book aid，再仅在相同 `table.grid tr td>div` 卡片区域查找 `<b>/<strong>` 下同 aid 的详情链接标题；无匹配标题时才回退到图片 alt。合法记录按 aid 去重，记录上限 500。此逻辑避免把相邻卡片标题配给封面。测试中的现代列表 fixture 断言提取出的 aid 为 `102, 104`，并逐一断言对应标题（`test/wenku8_read_dom_test.dart:697-702`）。未读取原始页面 DOM 或 fixture 内容。
- **空结果：** 仅当页面是 `search.php` 且没有提取到记录时才判断空结果（`wenku8_read_dom.dart:380-388`）。识别条件是 `#content` 中出现明确的中英文结果提示，或 `#content` 下存在无文本、无链接/图片的 `table.grid` 且分页是 `1/1`。否则脚本返回普通空 records，Dart parser 会因 records 为空而抛错（`597-627`）。本地 fixture 测试覆盖明确中文提示和空 `1/1` 表格（`wenku8_read_dom_test.dart:509-512,703-720`）。
- **搜索单本重定向：** `Wenku8BrowserSession.read` 仅对 `kind == list`、目标路径严格等于 `/modules/article/search.php` 的请求尝试转换；最终 URL 必须同源、path 精确匹配 `/book/<1-12 位非零开头数字>.htm`、无 query 和 fragment（`wenku8_browser.dart:326-365`）。随后以该 aid 提取并经 detail parser 校验页面 URL、书号、详情字段和封面后才返回一个列表记录。其他列表页不走此转换；排名页重定向测试确认仍失败（`test/wenku8_browser_test.dart:177-189`）。
- **host 与输出界限：** 导航前由 `_navigate` 检查配置 host 同源，落页后再次检查；DOM 提取脚本限制 URL host、记录字段、载荷和记录数，且只返回结构化字段。没有发现新分支放宽 host 校验或序列化 cookies/raw HTML 的路径。

## 剩余的非阻断边界

1. 当前搜索转换分支只检查 `target.path`，没有在进入重定向特例前校验原始 `search.php` 查询参数（比如重复或未知键）。正常 `source_api.search` 会构造已知查询，且最终内容仍须来自同源合法书页并通过详情解析，所以目前不构成跨站或伪造记录路径。为防未来内部调用误用，建议给重定向分支复用 list URL 查询校验，并在 fake 测试中加入重复参数、未知参数及 `aid` 参数的拒绝用例。
2. 空结果短语包括较宽的“没有找到 / 未找到”（`wenku8_read_dom.dart:382`）。它只在列表提取为零记录时匹配，并且范围限于 `#content`；当前没有证据显示站点会在有书目时把这些词放在无关内容中。建议加一条带无关文案的本地 fixture，确保未知空页仍抛错且提示词不会误判为合法空结果。
3. `test/wenku8_read_dom_test.dart` 的浏览器 DOM 集成测试依赖可选 Playwright 和 Chromium/Edge，缺依赖时会跳过（`722-725`）。当前测试代码表达了现代布局和两种空搜索结果的预期，但本轮没有执行，也不据此宣称所有运行环境都实际跑过集成测试。
4. 上一份 [会话持久化审查](WENKU8_SESSION_PERSISTENCE_REVIEW_0.1.14.md) 记录的 Windows WebView2 主框导航过滤缺口仍不在本轮两个目标测试覆盖内。Android 分支保留 NavigationDelegate 的同源过滤；未发现它能绕过本轮 Android 读取逻辑。若 Windows 仍属支持平台，应单独补齐并验证 WebView2 导航拦截。

以上是代码与测试源码复核，不是测试运行、真实网络结果或视觉验收；本轮未读取真实账号、Cookie 或原始页面 DOM。

## 根代理后续整合复核

2026-10-03：上面的复核保留为当时的审查记录，以下为根代理随后处理的事实。

- 单本搜索重定向现调用 `isWenku8SearchRequest`，先检查原始同源 search.php 的查询参数；重复、未知及不应出现的 aid 参数均有拒绝用例。
- 空结果提示词收窄为明确的无相关小说/作品/结果文案。新增“未找到加载组件”的未知空页面夹具，确认不会误当无搜索结果。真实空搜索表格含分页链接，因此结构判定允许分页，只要求首行空、分页 1/1、无图片或有效书链接。
- 确认同源 GET 跳到登录页时会启用当前 host 的浏览器模式，清除登录标记并通知 AuthCubit；旧原生 Cookie 尚报登录但浏览器没有会话的情况同样处理。挑战或临时网络失败不触发退出。
- 完整 Flutter 回归实际执行为 229 通过、2 个可选轻书架联网测试跳过。现代列表、明确无结果、带分页的空表格和未知空页的真实 Edge DOM 夹具均实际运行，依赖没有缺失。13 个本轮生产/测试文件分析无问题，记录分别位于 `build/wenku8-0.1.14/flutter-all-tests-delivery.log` 与 `delivery-analyze.log`。
- 新包 Android 实际输入 `Re` 并按键盘搜索后显示书目；独特无匹配关键词显示正常空状态。根代理已查看对应截图。完整设备范围和最终安装包摘要见 [设备记录](qa/0.1.14/device-checks.md) 与 [交付记录](releases/0.1.14.md)。

本轮工具列表没有 ask_dsh，未产生 dsh 桥报告；以上是根代理的磁盘日志、代码和设备复核，不冒充“桥复核”。Windows WebView2 的导航拦截边界仍保留，不据此宣称已完成 Windows 联网验收。
