# SeaBed 原站验证恢复（0.1.20+62）

用户在实体平板上打开 SeaBed 章节时，只见“原站要求浏览器验证，请稍后重试”和重试按钮。0.1.19 的模拟器直连通过记录不足以证明该设备可用。本轮修复验证恢复路径，不能把模拟器或离线夹具当作实体设备解除验证的证据。

## 实现

- `BiliSiteVerificationRequired` 保留实际失败的公开页面 URI、探针类型、源版本及移动/桌面模式。读取到自动验证中的页面时，最多再等 6 秒；仍受原操作总预算约束。明确需要用户验证时立即提供入口。
- 新增可见的 `BiliVerificationPage`，使用普通网站页面，让用户自行完成验证；按原请求保持 UA 模式。Android Bili 隐藏组件与可见验证页开启第三方 Cookie 接收；Cookie 值留在平台，不向 Dart 导出。`WenkuWebView` 的该选项默认关闭，文库8不传该选项。
- 确认时执行实际固定 DOM 探针，要求正常页面、精确同源/路径/完整查询，并拒绝未完成挑战、错误、空正文和不属于本章的分页。平台 Cookie flush 完成后再次核对 activeSource、sourceRevision 及页面生命周期。
- 仅暂存刚确认的公开章节/书目片段于 RAM，2 分钟、最多 8 项/合计 2 MiB。下一次原操作直接使用该片段，避免立刻重载已验证章节。只有 `www.linovelib.com` 与 `www.bilinovel.net` 的 `/novel/<nid>/catalog` 使用已确认的移动/桌面目录别名；其他文档保留实际主机。搜索不缓存验证结果，重试仍提交原站真实表单。
- 分页/滚动阅读器、详情、首页、搜索与目录错误页保留 typed cause 并显示恢复入口；取消、不再挂载、源/版本变化或错误对象已替换时不重放。书源与账号也有主动验证入口，成功返回不递增源版本以免使刚确认的片段失效。
- 章节与搜索探针先识别挑战再读取残留正文/结果，不能把同时含挑战标记与正文节点的页面视作成功。

## 验证与复核

- `build/bili-verification-2026-10/flutter62-final.log`：最终 Flutter 全量 417 通过，7 项可选检查默认跳过。最终仅补全一处 flow-control braces，不改变运行逻辑。
- `build/bili-verification-2026-10/analyze62-final.log`：21 个相关源码/测试目标无问题。
- `output/playwright/bili-verification/dom-check.json`：18 项真实 Edge 离线 DOM 场景通过。导出当前 Dart 字符串执行，网络全路由本地夹具；包含挑战+正文共存、loading 时挑战、自动验证标记、搜索残留结果，以及合法重复正文保留。未自动操作真实挑战。
- `UI-recovery.md`、`SESSION-review.md` 为 Luna 报告，根代理已阅读桥复核。SESSION 提出的探针顺序、缓存主机两处缺口已修正，并增加实际 JS/主机隔离回归。
- `FINAL-code-review.md` 的桥复核也已阅读：其发现的 Bili 阅读/详情过期响应缺口随后修正。Reader/HtmlReader/NovelInfo 在异步完成、失败发射及详情后续请求前核对当前 Bili 源与捕获 revision；不再仅清除 cause 而仍提交旧状态。新增 `bili_reader_recovery_test.dart` 14 项，覆盖两种阅读器保留 typed cause/同章重试、源或版本变化后丢弃成功/失败且不写历史、详情不继续发送旧请求。所有项纳入最终全量417。
- Android 实际公开页面与安装结果见下节；未据此宣称实体设备人工挑战已通过。

官方参考：[Cloudflare 移动端接入](https://developers.cloudflare.com/turnstile/get-started/mobile-implementation/)、[支持浏览器与嵌入式 WebView 限制](https://developers.cloudflare.com/cloudflare-challenges/reference/supported-browsers/)。这不是对该用户网络或设备被拦原因的确定诊断；不伪造挑战令牌，不导出会话，不关闭站点验证。

未删除文件、卸载/清除应用数据、commit 或 push。既有 UI/字体、横屏双页/仿真翻页、书源数据隔离均保留；本轮没有帧率修改或 120Hz 性能结论。

## 最终安装包与 Android 公开页面

最终构建日志 `build62-final.log`，APK 校验 `apk-verify62.log`，覆盖安装 `install62.log` 为 Success。此前 `build62.log` 仅是修补旧响应保护之前的候选，不能作为最终交付。ARM64 versionCode2062，x86_64 versionCode4062；ZIP、原签名、ELF和16KB对齐通过。正式目录 `build/releases/0.1.20/` 的两个 APK 与 `apk-verification.json` 复制前后摘要一致：ARM64 `9b27ea817bc5c58cf74db40bcee6061d7e348a5cbd19a72dd3fb636d1ad873c4`，x86_64 `c70b7af6a70d6373df65e4f32288d0678b611173161a7580cd3b4658748098f8`。

`device-4062/visible-verification-checks.json`：实际应用中的主动验证入口打开普通原站网页；取消返回书源页，再打开后确认正常页面，固定探针及平台 flush 后返回，来源仍为哔哩。根代理已查看 `verification-normal-site.png`，标题、可见网页、说明与全宽确认按钮布局正常。这一次原站未出现生产挑战，没有自动操作真实挑战，也不能将正常页面接纳称为用户实体设备验证成功。

`device-4062/checks.json`：默认直连首页2.34秒，`seabed` 搜索结果11.28秒，详情/整本目录5.25秒，正文可读。这些含 UIAutomator 和脚本开销，仅作单次流程观测，不是精准网络/性能基准。`seabed-reader-checks.json`：点击/滑动均改变页面，回页摘要与先前点击页相同。根代理复核搜索、详情、正文与点击/滑动后的实际图片；横屏双页正文正常，无底部截断，不显示页码/时间/电量。沿用本机既有第一章进度，检查未跨章；没有为了通过而清除阅读历史。

后续数据保留检查曾遇模拟器离线、未启动完成及返回后找不到底部导航；原始日志及 `upgrade-preservation-disconnected.json`、`upgrade-preservation-booting.json`、`upgrade-preservation-navigation.json` 保留，不将其改写为成功。等待启动完成并使脚本从明确的主界面继续后，再核对最终 `upgrade-preservation.json`。以上失败发生在数据检查工具，不能写成原站读取失败或实体平板故障已复现。

最终 `final-preservation-settled.log` / `device-4062/upgrade-preservation.json` 通过：两个 SF 导入示例可选择且重启后保留，内置 SF 存在，维基/读书之家内置入口缺席；文库8保存登录与公开首页正常。首次安装时间仍为 `2026-09-27 14:47:16`，未卸载/清数据；http_proxy 为原来的 null。设备已安装 x86_64 APK SHA-256 与正式交付文件相同。数据检查后的当前源恢复为文库8；没有导出账号 DOM、密码、Cookie、令牌或原始网络日志。`git diff --check` 通过，版本/交接路径/发布副本摘要复核通过。
