# 0.1.18 全局优化与书源扩展交接

唯一工程 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`，最终版本 `0.1.18+55`。接手HEAD ed65ed4，工作区保留了0.1.17等后续大量未提交修改，不能只按HEAD判断交付。没有reset/clean、批量删除、commit/push、卸载或清数据。先读AGENTS.md、`docs/releases/0.1.18.md` 与 `docs/qa/optimization-2026-10/INTEGRATION.md`。

## 已实现与关键接口

- H1：`html_reader_cubit.dart` 与 `reader_cubit.dart` 捕获请求及书源会话代数，成功/失败分支均拒绝晚到结果；关闭后不 emit。`source_api.readerChapter` 返回同一次 SourceChapter，字体保存在 state；普通正文就绪不等待历史存储。
- H2：`rust/src/request_policy.rs`、实际 `rust/src/wenku8/client.rs` 及 `lib.rs` 统一预算。普通 GET 5s 连接、14s 请求、16s 总预算；图片25/30s、后台章节120/150s、验证码组合16s、搜索索引回退16s。写操作不自动重试。不要把旧 worker 报告的图片120/150s当最终值。
- H3：`reading_progress.dart` 的单例队列按 300ms 固定窗口合并、串行 upsert；退出/后台/查历史有界 flush 2s，超时不并发写。ReaderPageOffsets 保留文字/图片锚点语义。统计仍独立。历史数据库仍按书源+书籍，不是每账号独立数据库；在途本地 I/O 无法撤回，强杀有最后写入丢失的实际边界。
- 性能：`frame_auto_scroller.dart` 按 Ticker 时间滚动；HTML ListView.builder 懒构建；`reader_pagination_cache.dart` 按完整内容、源身份/会话、有效布局、字体和排版键缓存，最多3项/累计100万 code units，不是总内存硬上限。重排算法改变需更新缓存算法版本。
- 注册/导入：`rule_source_registry.dart` 持久化并串行写配置，ID→origin 在移除后仍保留；`rules/` 严格数据模型/GET执行，`rule_book_source.dart` 适配到旧接口；`rule_source_manager.dart` 是文件/HTTPS导入 UI。保留旧三源 ID；规则书籍 `src:<id>:<base64url(url)>`。移除规则不能顺带删除旧书籍/历史。
- 内置包：`assets/book_sources/bundled.json` 有 SF、读书之家和条件性维基；用户说明 `docs/BOOK_SOURCE_IMPORT.md`，本地样例 `docs/book_sources/SF-lightnovel-example.json`。Legado只兼容明确 CSS/JSON 子集，不能执行任意JS/登录/加密。
- 哔哩：`bili_api_source.dart` 是独立SourceId.bili，ID `bili:<nid>` / `bili:<nid>:<cid>`；经lnovel.animes.garden API，不能改写旧lnovel.tw / lnv:。真实榜单分页、按页匹配书名、分卷最多3并发保序、30s整体目录/80卷/10000章，单响应2MiB/单请求10s，整体run也有硬期限。没有关键词/作者搜索接口，UI明确标注能力；非文库8标签不跳文库8分类。图片走自身无凭据请求头。最终是明确标注的“试用”入口：实测API原文有重复段落，选源/推荐/详情均显示限制；不可宣称正文完整性通过，不可二次套用上游cid洗牌或全局去重。

源选择只影响发现，已打开书籍按其自身 ID 路由；各源本机书架/历史隔离。公开规则与哔哩不读取文库8或轻书架凭据。不恢复数据分组/设置总页，不恢复 Hero/封面淡入，不改已验收 PTQ 几何、不透明空白纸背、横屏双页、无页码/时间和全宽操作区。

## 实际验证与产物

最终全量 `build/optimization-2026-10/flutter-release55.log`：336通过、7项可选在线跳过。`analyze-release55.log`：30目标无问题；`rust-network-final.log`：7策略用例通过，其他Rust公网/人工夹具未运行。独立规则在线最终日志 `bundled-live-direct-final.log`：schema、SF、读书之家通过，维基跳过；早期维基直连失败仍保留。

Android API35 x64 安装版数据保留，来源管理/实际文件选择器/HTTPS JSON/重启保留已检查。SF 与读书之家正文和点击/滑动/返回由主代理逐张复核；截图不能证明帧率。文库8真实搜索和跨页48本、详情/作者查找/正文通过。轻书架本次仍502，登录标记前后保留，不冒充认证失效。

+55最终安装另见device/installed-build55.json、upgrade55/import-retained-result.json与final55/：两个导入源实际选择经重启保留，哔哩试用入口和详情提示截图已root复核。最终切回文库8，首页实际书目/封面正常，重新打开账号区确认登录保留（login-marker-followup.json）；切源即刻未读到标记造成的原始QA断言失败保留，不能从该瞬时bool推断丢登录，也不应删除原失败记录。

最终APK是 `build/releases/0.1.18/LiteTale-0.1.18-arm64-v8a.apk` 与 `LiteTale-0.1.18-x86_64.apk`，校验见同目录apk-verification.json；版本码2055/4055，原签名，x64已原位安装且安装摘要匹配（device/installed-build55.json）。+53/+54保留在build/optimization-2026-10/pre-bili-build53与pre-html-build54，不交付旧构建。

## 桥复核与下一位接手注意

主代理已读并整合H2-network-bounds、H1-H3-review、S2-rule-engine、S2-registry-review、P-pagination-cache、BILI-API-probe、BILI-adapter、BILI-upstream-parser-review中的“桥复核”。发现并修复旧catch会话漏检、移除后ID跨站重用、预览dropdown值、正文分页“下一页”误跟随，以及整个HTTP操作在流取消卡住时没有硬退出的问题。

DSH hub当前未运行，任务由用户授权的Luna xhigh承担；没有虚构DSH执行。后续主代理仍需做动效/画面验收，不可只委派无视觉工具的worker。

哔哩最初匿名六端点与部分章实测成功，最终完整Dart在线累计三次首榜单超时，失败在bili-adapter-final.log与bili-live-integration.log。Android榜单匹配、详情及第一章章内点击/滑动/返回通过，但序章API已有46个裸p和10组重复签名；固定上游源码有重排/过滤且无另一份原文。root对单章执行一次force=1刷新20.84s超时，未读到新内容，不在生产使用force刷新。诊断摘要不含正文。阅读QA初次跨短序章抓到spinner，不能算翻页成功；后续long-chapter单独复核才证明章内正常。详见INTEGRATION.md与BILI-upstream-parser-review.md，不从MockClient或旧200推断正文正确。轻书架上游恢复后才能验收在线正文与刷新；不能擅自猜API镜像、改DNS或清凭据。

未取得物理ARM64/120Hz性能数据。继续优化先在用户真实设备测冷开书、首翻、连续拖动、长章滚动、字体重排和旋转；不要用本机缓存热命中微秒数证明120fps。规则DNS重绑定尚无连接固定防护；公开源详情部分缺封面/作者，读书之家来源/打印文字可能保留，均在S3报告列明。

后续所有动作保留本工作区，禁止批量/递归删除和擅自提交。需要查某项线上结果时读确切device JSON与报告，不重复已经通过的完整工程工作。
