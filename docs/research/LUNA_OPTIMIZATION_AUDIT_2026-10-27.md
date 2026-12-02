# LiteTale 首轮优化审计

日期：2026-10-27。范围为有限只读审计，目标是给后续优化排序，不实施修改。

检查了请求与缓存路径、iOS Glass/主题切换路径、Android 音量翻页及 EPUB 读取缓存，并用 REA 检查当前交付 IPA/APK 的包结构。没有修改生产代码、配置、索引、分支或交付物；没有运行测试或构建。审计开始时工作树已有大量未提交改动，本报告和 `build/qa/luna-optimization-audit-2026-10-27/rea-evidence.json` 是本轮唯一新增内容。

## 优先建议

| 顺序 | 类别 | 结论 | 当前证据等级 |
| --- | --- | --- | --- |
| 1 | 请求生命周期 | 幻梦请求在调用方变陈旧后不会收到取消信号；陈旧队列项可能仍会发出，已在途项不能立即中止。建议先补取消传播。 | 源码已观察；用户可感知的排队影响待设备验证 |
| 2 | 请求时延 | 不应仅凭 Windows 上约 2.8 秒整链样本调整 350ms 间隔或 16 项上限。先拆分排队、网络、解析耗时。 | 有单次整链测量；分阶段数据缺失 |
| 3 | 缓存内存 | 书籍详情缓存最多 32 项，但没有按大小预算；大目录可能远大于短目录。先量化，再决定是否加权淘汰。 | 源码已观察；实际内存影响未测 |
| 4 | 安装包体积 | 默认字体在 IPA 中约占 7.94MB 压缩体积，值得作为安装包体积候选；这不能说明启动或字体加载慢。 | REA 对交付 IPA 的包内观察 |
| 5 | iOS Glass/主题 | 主题切换会截取完整窗口并保留一帧图像；尚无实体设备帧时/内存数据。先测后决定是否降采样或缩小截图。 | 源码已观察；性能推断待测 |
| 6 | 交付验证 | Android ARM64 实机与最终 iOS IPA 实机尚未覆盖；旧版 EPUB 冷启动结果不可直接套用到当前包。补精确包摘要的定向设备验收。 | 来自现有交付记录；非本轮设备实测 |

## 1. 幻梦的陈旧请求仍可能占用队列

**观察到的实现。** `ReaderCubit.loadChapter` 构造了 `isCurrent` 闭包，并在 `await` 返回后拒绝更新陈旧页面；但 [`source_api.dart`](../../lib/sources/source_api.dart) 的 `readerChapter` 只把该闭包传给 Wenku8，其他来源仍直接调用 `adapter.chapter`。幻梦 transport 的 `read(Uri)` 没有取消参数，`close()` 只让 ReaderCubit 的后续状态更新失效，未取消已提交的网络任务。首页和搜索也采用 generation/request 编号丢弃迟到结果，但没有把取消传到 HTTP 层（[`recommend_cubit.dart`](../../lib/pages/home/recommend_cubit.dart)、[`search_page.dart`](../../lib/pages/search_page.dart)）。

相关位置：`reader_cubit.dart:136, 170, 181, 954`；`source_api.dart:448, 458, 460`；`huanmeng_http_transport.dart:31, 49, 54, 70, 110`；`recommend_cubit.dart:158, 163, 175, 188`；`search_page.dart:84, 92, 115, 120, 130, 139`。

**队列边界。** 幻梦队列按全局 FIFO 串行，同 URI 的并发读取合并，最多容纳 16 个未完成的不同 URI（包括在途项）；9 秒预算从入队开始计算。已过期且尚未开始的任务会在轮到时检查剩余预算并跳过网络；现有单测覆盖这一保护，本轮未运行。若陈旧任务在预算内轮到，它仍会发起请求，因为 transport 不知道页面已切换。已在途任务也不能因切章、改搜索词或离开页面而立即 abort；但底层请求仍受剩余预算/超时限制，所以不能据此说任务会无限挂起，也不能推导成每个排队项必占 9 秒。多个陈旧请求可能令新的前台请求等待或耗尽自己的总预算，实际发生频率尚未测。

**没有发现幻梦预取挤占。** 阅读器预取只走本地 EPUB 或 Wenku8，幻梦没有 reader prefetch（`source_api.dart:466, 475, 482`）。Wenku8 的浏览器预取延迟 900ms；已有前台操作时不会启动，前台操作会取消后台 fetch（[`reader_chapter_prefetch.dart`](../../lib/services/reader_chapter_prefetch.dart)、`wenku8_browser.dart:295, 299, 302, 335, 345, 352, 375`）。不要把 Wenku8 的保护路径误判为幻梦队列故障。

**建议。** 将取消 token 从搜索/阅读 generation 传入来源适配层，再传到幻梦队列及 socket。陈旧的排队任务应在仍无人等待时移除；已在途任务应能中止。相同 URI 有多个当前等待者时，要保留共享请求，最后一个等待者取消后才关闭底层请求。保留固定 HTTPS origin、匿名来源身份、Retry-After、350ms 间隔、9 秒总预算与无自动重试。成本中等，涉及共享请求所有权和来源接口；回归需覆盖重复请求的单个/全部等待者取消、过期队列不启动、前台新章不被陈旧请求拖住、429 后无第二通道、同书源身份不串线。本轮没有运行这些测试。

## 2. 先拆分时延，再调整队列参数

现有记录中唯一明确标注时长的整链样本是在 Windows 上以 iOS 请求配置完成首页、续页、搜索、234 章目录及 411 字正文，约 2,796ms。iPhone 17/iOS 26 模拟器验证了生产 API 链路，Android +77 的 x86_64 模拟器也做了功能验收；两份模拟器记录都没有请求级排队、连接、响应体、解析分段计时。本报告不把 Windows 样本归为 Android 或 iPhone 设备时延。见 [`IOS_HUANMENG_2026-10-26.md`](../IOS_HUANMENG_2026-10-26.md)、[`1.1.0-android-material-fix1.md`](../releases/1.1.0-android-material-fix1.md)。

建议先在 QA 检查中对首页、续页、搜索、目录和切章记录 `queue-wait / transport / decode-parse / end-to-end`，在实际设备与网络上重复采样并报告中位数和高分位数。只记录操作名、耗时、状态和字节数，不记录完整 URI 查询、正文、Cookie 或账号信息。当前证据不足以判断 350ms 间隔是主要等待，也不支持提高并发或队列容量；收到 429 后仍须严格遵从 Retry-After，不换域、不换通道、不清登录。

## 3. 详情缓存有条数界限，没有字节预算

[`source_api.dart`](../../lib/sources/source_api.dart) 中 `_detailCache` 是普通 Map，`novelInfo` 写入完整 `SourceBookDetail`，超过 32 项后移除最早插入项；条目大小没有上限或权重。`novelReader` 对非 Wenku8 来源可复用该详情。幻梦目录预算最高 10,000 章（[`huanmeng_source.dart`](../../lib/sources/huanmeng_source.dart):26, 300），因此 32 个短目录与 32 个长目录的保留成本可能差很多。这是潜在内存成本，不是已观测的内存耗尽。

缓存身份目前按书源 ID 区分；Wenku8 登录/会话失效、轻书架 session 清理、规则源 revision 更新、本地 EPUB 重导入均有单独失效路径（`source_api.dart:58, 72, 359, 408, 415, 713, 730`）。幻梦是匿名来源，旧导入规则仍使用独立 `src:` 身份；本次没有发现来源/账号数据合并。打开书籍详情会重新获取详情并覆盖缓存，因此没有证据要求给这份缓存强加 TTL。

建议只在内存采样证明有价值后，按目录元数据大小加权淘汰并设置单项上限；可先记录缓存保留项数和估算字节数，不记录书名或章节内容。若修改，覆盖 1 章与 10,000 章目录、32 项压力、Wenku8 账号切换、规则源更新、轻书架 session 清理与本地 EPUB 重导入。代价中等；是否需要 TTL 应由详情刷新语义另行决定。

## 4. 默认字体是安装包体积候选，不是已证实的加载瓶颈

REA 对当前 IPA `12b0951cf18b768f885a447fea929583dc152b76222e6fa29841de65db58cc57` 的完整 ZIP 条目清单显示，`LXGWNeoZhiSongPlus.ttf` 原始大小为 **12,756,806 字节**，ZIP 中压缩后 **7,944,399 字节**；IPA 总长 34,292,624 字节。字体在 [`pubspec.yaml`](../../pubspec.yaml):97 注册，并由 [`main.dart`](../../lib/main.dart):63,72 设为应用默认字体，因此它影响安装/更新包大小。

这个包内观察不等于应用启动时立刻解码完整字体，也没有测量字体首次绘制耗时。当前字体同时是 UI 默认与阅读默认；不能直接改为按需下载而不验证无网首开、阅读覆盖率和回退字形。若安装包大小确实优先，先以真实 UI 文案和长篇章节字符集评估子集/全量分离，再做离线缺字和用户导入字体回归；否则保留现状。分离字体会增加资源缓存、离线回退和字体选择复杂度。

## 5. iOS 主题切换的整窗捕获需要实体设备测量

[`AppleThemeReveal.swift`](../../ios/Runner/AppleThemeReveal.swift):54 在主题切换时用 `UIGraphicsImageRenderer` 对整个 `UIWindow` 执行 `drawHierarchy`，再把捕获图覆盖在新主题上；动画保持 680ms。这个路径确实会创建全屏快照，但本次没有帧耗时、峰值内存或设备热状态数据，不能据此声称当前主题动画卡顿。Glass Surface 使用原生 `UIVisualEffectView`（`AppleGlassPlugin.swift:58`），目前模拟器验收的是外观和交互，不是滚动帧率。

建议只测 iOS 26 真机及代表性 iPad：主题首次切换、连续快速切换、首页/书架滚动中的帧时和峰值内存。如果整屏捕获占用明显，再评估限制 snapshot scale 或缩小捕获区域，同时复验原生玻璃和工具栏仍被正确捕获。代码代价低至中等，但降采样可能让文字变糊，不能先改再猜。

## 6. Android EPUB/音量翻页与交付覆盖

源码检查没有发现当前 Android 音量键处理的明显静态缺陷：读者订阅期间每次物理按下只发一个 `UP/DOWN`，长按重复事件不会连续跳页；没有阅读器监听时保留系统音量行为（[`MainActivity.kt`](../../android/app/src/main/kotlin/opensource/wild/MainActivity.kt):148,162,174,180,187）。本地 EPUB 缓存已按权重/TTL 限制，包括分页布局、页图、章节投影和原生组件池（[`epub_css_reader.dart`](../../lib/services/epub/epub_css_reader.dart):32,43；[`local_epub_library.dart`](../../lib/services/epub/local_epub_library.dart):63,70,76,82）。

旧 Android +72 的 EPUB 报告曾测到一个长章冷 `prepare` 为 8,904ms，但该数据属于旧包和 x86_64 模拟器，不足以宣称 1.1.0+77 仍有相同等待；+77 的最终 Android 运行记录聚焦 Material 与幻梦链路，最终 ARM64 包没有实体设备测量。建议仅对 +77 精确 SHA 的 ARM64 包补一次长章冷/热打开、连续章节、翻页/音量键、旋转和内存检查；若冷打开仍慢，再用分段计时定位 ZIP 投影、CSS 分页还是 native bridge。CSS 或分页算法在此之前不建议重写。

当前 iOS build18 IPA 是未签名设备包。iPhone 17 模拟器已对生产幻梦 API 和原生玻璃做验收，但没有实体 iPhone/iPad 对该 IPA 的安装测试。当前 Android +77 的设备运行证据来自 x86_64 模拟器，不代表 ARM64。若要把交付风险降到最低，应按精确工件摘要做一次 iOS 签名侧载烟雾检查及 Android ARM64 真机检查，重点覆盖首页/搜索/切章、主题/玻璃滚动与长 EPUB；现有记录未测这些设备上的帧时和峰值内存。

## REA 包分析证据及限制

可复用完整 REA 证据包：[`rea-evidence.json`](../../build/qa/luna-optimization-audit-2026-10-27/rea-evidence.json)（8 条 Evidence 记录，导出 bundle 的 unknowns 列表为 0 条，664,168 字节；该数量只描述 bundle 中的 unknown 管理记录，不表示本审计没有未验证问题）。关键 Evidence ID：

- iOS IPA 外层身份：`ev_3395bea67ac037b32d5f17f8cfa3c4a14585b677629665467d1466c7ce2dc783`；摘要视图 `ev_df12ead41f5c7f26dc0424f9399f186dd9312e1b6bba55b0997ce0e12888718c`；完整包条目清单 `ev_e352cfe41521276bde9070999c1d04167847499779f9580b4097c63a508ff8e7`。
- IPA 应用图推断：`ev_3b93c7e3de8e893b1cb6fc39d4a14426e7cfa7eabeef14117d717806aecaf9e7`，其视图 `ev_c492885a3c512ed8a2fd45153faf9c4a5699a7b69c336a4558926377b2b1fcbf`。此项 authority 是 analyst-inference，仅用于包结构导航，不当作运行时调用证据。
- Android APK JADX 包摘要：`ev_be053d1611e0bb8b7e71b59a1ac5524c9d0dfdab72ef9a99da28c8199de3f1b3`，视图 `ev_aa5008733c0d7e3b0de9e57efbe73df51b3647c6b315015e17e53dc173c31f04`。对应 APK SHA-256 `6dbd2b25b37854fc71e48312a8e6ccc6323f9b84f64d7cb98ef2bea7707cb846`，包名 `io.github.metammy07.novels`，1.1.0 / versionCode 2077，target SDK 35。该 JADX 摘要不验证签名、设备行为或性能。

REA 的完整 IPA 清单覆盖 434/434 ZIP 条目；静态包分析不能证明请求时延、Flutter/原生帧率、字体首次加载时间、真实账号隔离或物理设备内存。既有模拟器/联网验收引用自其交付记录，本轮没有重跑全套测试，也没有做实体设备测试。

## 建议实施顺序

1. 先设计和实现端到端取消，并为 Huan 队列共享请求保留等待者语义；之后跑定向 stale-search/stale-chapter/429 回归。
2. 用 QA-only 分段计时采样当前 1.1.0 交付路径，并补精确哈希的 Android ARM64 与 iOS 签名设备烟雾检查。
3. 依据缓存内存与 IPA 体积目标决定是否做权重淘汰和字体子集；对 iOS Glass 仅在真机帧时数据指出问题后再调整。
