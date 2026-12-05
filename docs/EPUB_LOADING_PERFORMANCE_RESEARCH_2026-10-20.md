# 本地 EPUB 加载响应调研

2026-10-20。范围：按用户要求先调研；没有修改生产阅读器、安装或重新封装 APK。当前研究对象为 LiteTale 1.0.0+71 fix3；本地 EPUB 继续不使用仿真翻页，原书 CSS、自选字体、横屏双页和整书连续阅读仍是后续优化约束。

## 结论和证据等级

本地文件并没有天然免除解析、字体加载、浏览器排版和图像传输成本。LiteTale 目前把部分可延后的工作放在首屏之前，而且重新打开／目录跳转不能复用既有 CSS 排版会话。应先调整工作依赖和缓存生命周期，再考虑增加预载数量。

- **源码确认**：首屏要等待当前章完整分页位置；某些情况还等待前、后章完整读取及排版。新 reader 会生成新会话键，布局和页图没有持久缓存。
- **受控计时确认**：本机样本读文件约 0.6–7.8ms；原始章节文档准备中位数约 0.9–263ms；不同大章节的浏览器准备约 0.7–1.8s。逐页收集范围在这些大章节中另外占约 70–345ms，不能把全部耗时归因于它。
- **发布包静态证据**：REA 分析 Anx Reader 1.14.0 实际 APK 内的模块，确认其资源引用缓存、章节按需接口、基于 section size 的进度计算。它不是先枚举全书每个显示页面才能提供进度。
- **尚未确认**：用户平板上各步骤的具体耗时占比；Android WebView 创建、跨 isolate／MethodChannel、PNG 绘制编码与 Flutter 图像解码的实测成本。本轮桌面计时不包含这些，也不是跨阅读器速度排名。

建议的落地顺序是：**原生阶段计时 → 当前可见跨页优先 → 复用归档／资源／会话 → 延后范围枚举 → 对比直接 WebView 显示与现有 PNG 方案**。不要靠取消原书字体、简化 CSS 或缩小预载窗口而破坏已有排版。

## 1. 参考阅读器：哪些做法有证据

截图中的清单仅作为调研线索。闭源产品的流畅表现不能反推具体缓存机制。

| 阅读器 | 已核实的机制 | 对本项目的意义及边界 |
| --- | --- | --- |
| Apple Books | 官方文档确认 EPUB 导入和下载后离线访问 | 没有取得其排版缓存键、章节预取或资源调度源码；不声称已逆向内部实现。见 [导入说明](https://support.apple.com/en-gb/guide/books/ibkseed72068/mac)。 |
| Google Play Books | 官方说明自有 EPUB 可上传到书库、下载离线阅读，并区分原始页／流式文本 | 上传可能有其他处理环节，不能视为与本机直接打开 ZIP 相同的链路，也没有同设备性能基准。见 [上传说明](https://support.google.com/googleplay/answer/11012086?hl=en)。 |
| Reasily | 官方 FAQ 明确采用 Android WebView，多书同时打开增加内存，关书可释放 | 可以学习使用浏览器呈现原书样式和管理生命周期；其预取预算、缓存键没有证据。见 [开发者 FAQ](https://reasily.blogspot.com/2020/04/faq-why-is-memory-usage-so-high-how-to.html)。 |
| Calibre | 书籍转换结果落盘复用；后台 worker 可预热；WebEngine 按资源 URL 取已转换文件 | 值得学习把昂贵预处理保存在磁盘，避免每次重开重做。冷开仍先处理全书相关资源，不能称为“仅首章解析”。见 [转换缓存](https://github.com/kovidgoyal/calibre/blob/dc29097d6ef22d32e5af85ce0d822cc7c08a64ea/src/calibre/gui2/viewer/convert_book.py#L228)、[转换过程](https://github.com/kovidgoyal/calibre/blob/dc29097d6ef22d32e5af85ce0d822cc7c08a64ea/src/calibre/srv/render_book.py)。 |
| Starrea | 已确认是 Starry Apps 的 Windows EPUB 产品，微软商店 ID 为 9NK7HZ90B3S6 | 没找到官方源码，也没有取得发布包运行证据；不将第三方评价当性能基准。见 [官方产品页](https://apps.microsoft.com/detail/9nk7hz90b3s6?hl=en-US&gl=US)。 |
| Flow | 应用会并发载入全书章节 DOM；自带 epub.js 会在 opened 完成前准备非 HTML 资源 URL | 可研究搜索和进度；没有并发预算的全书载入不宜直接照搬到手机。见 [固定版本源码](https://github.com/pacexy/flow/blob/36f3cc7c4581f62ff6d72b75641c674020bb1e9f/apps/reader/src/models/reader.ts#L331)。 |

另补充两种与现有引擎更接近的公开参考：

1. **Readium Swift 的有界调度**：先当前 view，再按阅读方向、反方向依次载入。该快照默认前 2、后 6 个 `Publication.positionList` 位置，**不是 2／6 章或实际显示页**；整资源加载会超过剩余位置预算。WebViewServer 的资源 FIFO 为 8 项、每项有 256KiB read-ahead；这不是应用总内存上限。修改 CSS 仅逐出已注入 CSS 的 HTML，保留图片等资源。[调度源码](https://github.com/readium/swift-toolkit/blob/02c488f0a98694ed01d14b6225d0c077f76f15d3/Sources/Navigator/Toolkit/PaginationView.swift#L219)、[资源缓存](https://github.com/readium/swift-toolkit/blob/02c488f0a98694ed01d14b6225d0c077f76f15d3/Sources/Navigator/EPUB/WebViewServer.swift#L357)。该研究快照含 4.0 alpha 开发，不能作为稳定 SDK 版本推荐。
2. **Foliate 的资源生命周期**：href 对应 Blob URL，依赖图与引用计数共享资源，归零后撤销；成功切章后卸载旧章。本次没有找到上游 paginator 自动预排相邻章的证据，不能把“采用 Foliate”直接等同于已有无缝预取。[Loader](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/epub.js#L706)、[章节切换](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/paginator.js#L1006)。

完整外部核验和版本边界见 [参考笔记](qa/epub-loading-2026-10-20/reference-readers.md)。只采纳设计思路；后续若复制代码，须单独核对许可。Calibre 为 GPLv3、Flow 为 AGPL-3.0，不能按宽松许可模块直接粘贴；Foliate 为 MIT、Readium Swift 为 BSD-3-Clause。Anx 包中的 Foliate 模块许可不能代替 Anx 整个应用的许可。

## 2. LiteTale 当前的真实等待链

代码定位以本轮工作区为准；该工作区有此前改动，不把 Git HEAD 当成整个 APK 的源码身份。生产 JS 与最终 APK 的字节一致性另行验证。

```text
loadChapter / 恢复位置
  → 新 EpubBookFlow、新 EpubCssReader
  → 当前章：规范化 JSON → 原 ZIP 校验缓存 → XHTML/CSS/资源构造
  → 字体副本 → Android prepare → WebView → 字体/图片/布局就绪
  → 逐页 goTo 收集本章 DOM 范围 → prepare 返回
  → 条件读取和排版前章 → 条件读取和排版后章
  → 当前页 PNG 预热（单页1张／双页2张）
  → ReaderLoaded → Flutter 图像解码／实际显示
```

### 首屏之前处理相邻章

- [reader_cubit.dart:647](../lib/pages/novel/reader_cubit.dart#L647) 配置 CSS 窗口 32 页、每方向相邻章上限 1。
- [epub_book_flow.dart:155](../lib/services/epub_book_flow.dart#L155) 先排当前章；位置在前 8 页内且有前章时，**完整排前章**，仅取末尾最多 8 个页面引用作前缀。随后 `await _fill`，窗口未满又可完整排后一章。
- [reader_cubit.dart:735](../lib/pages/novel/reader_cubit.dart#L735) 得到窗口后仍等待页图，之后才发布状态。状态发布不等于 Flutter 已完成图像解码和首帧。

因此，“短当前章＋长相邻章”是应优先覆盖的场景。不能简单移除前缀：跨章连续性、双页奇偶、当前位置都依赖窗口结构。

### 缓存存在，但层次不够

| 内容 | 已有复用 | 仍重复的部分 |
| --- | --- | --- |
| 章节 JSON | 12 项／4MiB／30 分钟缓存 | 未命中需解码；CSS 分支仍先构建旧格式 ReaderDocument |
| 原 ZIP | 1 本／128MiB／10 分钟字节缓存；命中免重复读盘及外层校验 | 每次 publication 建新 parser，重新 SHA-256 全 ZIP、遍历中央目录，再构造当前章。不是每次解压全书 |
| 资源与字体 | 单次文档内按摘要去重；一次加载共享字体读取 Future | 各章节 prepare 重传 HTML、资源 Map 和完整自选字体；默认宋体／JS 每个原生请求重新读取 assets |
| 原生章节会话 | 最多 3 个 WebView | 重开／目录跳转产生新 reader nonce，无法命中旧页键；没有持久布局缓存 |
| PNG | 10 张／16MiB／10 分钟，同页请求合并 | 没命中仍需选页、原生绘制、PNG 编码、桥接和 Flutter 解码；前台与后台任务共用串行队列 |

定位：[publication](../lib/services/epub/local_epub_library.dart#L268)、[parser](../lib/services/epub/epub_parser.dart#L347)、[reader 会话](../lib/services/epub/epub_css_reader.dart#L26)、[原生资源](../android/app/src/main/kotlin/opensource/wild/EpubPageChannel.kt#L120)。是否发生整 ZIP 的跨 isolate 物理复制、Chromium 是否在内部复用字体，本轮未实测，不能仅凭参数推定。

### 整章范围枚举和截图是两条独立成本

[epub_page_engine.js:120](../lib/assets/epub_page_engine.js#L120) 在首屏 ready 前逐页 `goTo`，收集 DOM 起止位置。上游会做可见范围几何探测。此循环**没有逐页生成 PNG**；PNG 只在 capture 时生成。

[EpubPageChannel.kt:190](../android/app/src/main/kotlin/opensource/wild/EpubPageChannel.kt#L190) 的 prepare 轮询包含逐渐生成的 pages 数组，有重复序列化／解析的可能；实际次数未测。capture 轮询已经只查 ready/selected/error，返回 PNG 字节，**不能再次声称每翻页重传整章正文 JSON**。

另有条件性预热缺口：首屏从 window.index 预热两页，双页实际从 `floor(index/2)*2` 显示。若选中索引为奇数，实际左页可能未提前 capture。此结论来自代码，尚未在设备复现。[预热](../lib/pages/novel/reader_cubit.dart#L777)、[双页布局](../lib/services/reader_viewport_layout.dart#L45)。

## 3. 本机 REA：分析实际发布资产

已阅读 `E:/rea/使用说明.md` 及 `reverse-engineer-anything` 技能。使用已部署 REA；未重新安装、修改 REA 配置或执行第三方应用。

- Anx Reader [1.14.0 正式 APK](https://github.com/Anxcye/anx-reader/releases/tag/v1.14.0)，27,520,363 字节，SHA-256 `ac17738ddd11c2b1834494b1a31d494384fcabefa8501c9587ab63fef20b1eb4`。
- 本轮逐一核对所分析文件与 APK ZIP member 完全相同，非拿普通仓库目录冒充发布包。
- REA `analyze_javascript_application` 选择实际资产 `src/view.js`、`src/progress.js`、`src/epub.js`：72,528 源字节、11,745 AST 节点、3 个文件解析成功、0 个解析失败。89 个其他库存文件未选中；关系图仍有未知，**不是整个 Anx 应用完整逆向**。
- 父证据：`ev_37688dd8cef4c63ee5f44134fd048706798f51171b530c5effe44f6f958ff069`；摘要视图：`ev_62bacb92bee10505326defb6e98f7bef077a7b89c4f6543b3441a64ce29efd91`；view 模块视图：`ev_dd2c9c42cabd512db8942e026b51ce4059d75e605ab44ea9f0b6518bb9804a48`。

所分析模块摘要：

| APK 内模块 | SHA-256 |
| --- | --- |
| src/view.js | `174174784ebfa63c01fa582edf334d672f97494639b05a629cff87074d07b315` |
| src/progress.js | `544f5e90babc0cb31c5caf971a5f06dd6249ec06600cb62f672fa7179811fde1` |
| src/epub.js | `9bd9379153d47663860ea9dbd8e1982727419b60b90ea57fa1bb35389b43d61f` |

发布字节的人工核对与 AST 记录相互补充：view.open 建 SectionProgress，再选对应 renderer；SectionProgress 用各节 size 计算位置／比例；Loader 以 href 缓存 URL，用依赖引用计数回收。它们说明可以把“进度可用”与“遍历所有显示页”解耦，不证明全部闭源／原生行为都已覆盖。

对照源码固定为 `356b7183e8463e7c60d84a72502d0055e55a19fd`；[Flutter 的 EPUB 页面](https://github.com/Anxcye/anx-reader/blob/356b7183e8463e7c60d84a72502d0055e55a19fd/lib/page/book_player/epub_player.dart#L1213)直接把 InAppWebView 放在页面中，叠加阅读控件。该事实来自源码；本轮没有运行完整 Anx APK 或声称已测其翻页帧率。原始 REA 记录在私有 `build/research/epub-latency-2026-10/rea-anx-*.json`，可移交摘要见 [REA 摘要](qa/epub-loading-2026-10-20/rea-anx-summary.json)。

## 4. 受控计时与限制

环境：Windows 11、AMD Ryzen 9 7845HX、Dart 3.7.2 桌面 VM、Edge 155.0.4283.62 无头模式。使用用户之前提供的五本测试 EPUB；不上传、不执行书内脚本。Node 拦截资源，禁止访问离线阅读 origin 以外的网络。

浏览器执行的是从最终 fix3 x86_64 APK 提出的**同一份**适配器与 paginator，只增加时间戳；本轮没有改变 ready 条件、跳过分页或修改原书。APK SHA-256 为 `3e0b7a1f6024d4e0d70d3bc7b1c5bcd525256b8f3ee4a94a5e80b20a21764fdc`。资产摘要与源码逐字节匹配记录见 [artifact.json](qa/epub-loading-2026-10-20/artifact.json)。

每个浏览器用例 5 次、共 35 次，每次新建隔离 context；仍不代表 OS／Chromium 内部缓存已清空。表中为中位数，单叶视口 640×900、正文区 488×814、字号 20、行高 1.6。起点为 startEpub，**不含 bootstrap，也不含 Dart、Android、PNG 和 Flutter**。资源已经预先投影到磁盘；Playwright 路由本身有传输开销，因此不是平板首屏耗时。

| 样本／章节 | 本次单叶页数 | 浏览器准备 ms | 其中全章范围枚举 ms |
| --- | ---: | ---: | ---: |
| 禁书目录8，封面 | 1 固定页 | 409 | 不适用 |
| 禁书目录8，章节索引36 | 36 | 728 | 70 |
| 浴缸生活，第一章 | 69 | 1,465 | 217 |
| 同上＋自选颜真卿字体 | 69 | 1,828 | 217 |
| 末日8，章节索引15 | 81 | 1,629 | 345 |
| 末日11，章节索引22 | 62 | 1,337 | 230 |
| css_test，第一章 | 2 | 91 | 1 |

自选字体为已有 QA 浏览器副本，13,356,944 字节，SHA-256 `d528e82f57023493f82e4fa84192849ff3dd1b50c4015f8a161bd99c2b91f568`，原用户文件未改。两种字体用例之间的总时长差**不是字体加载的独立因果成本**，也不能据此承诺节省 363ms。

另外各做 1 次细分观察：例如末日8这一章初次 goTo 约 708ms，之后等待 `doc.fonts.ready` 约 532ms，范围枚举约 342ms。大头在枚举之前已经存在。单次拆分仅用于定位下一轮插桩位置；不能把“从启动到 fontsReady”都说成字体解码时间，初次 goTo 也包含文档装载及排版。

已准备章节内的 `EpubEngine.select` 中位数约 9–10ms，固定页约 6ms；这是桌面 JS 选页，不包含 Android 截图和 Flutter 显示，更不是设备完整翻页延迟。

Dart 另按原生产函数 `readEpubPublication` 测试，4 次额外预热后取 7 次；不含 isolate、MethodChannel：

| 样本 | 文件读取一次 ms | 文档准备中位数 ms | 单独全 ZIP SHA-256 中位数 ms |
| --- | ---: | ---: | ---: |
| 禁书目录8，封面 | 6.0 | 168 | 145 |
| 禁书目录8，索引36 | 同一次读取 | 263 | 149 |
| 浴缸生活，第一章 | 7.8 | 122 | 69 |
| 末日8，索引15 | 3.0 | 83 | 66 |
| 末日11，索引22 | 4.1 | 96 | 75 |
| css_test，第一章 | 0.6 | 0.9 | 0.1 |

读文件没有清 OS 缓存；SHA 的独立计时与文档准备计时有包含关系，**不能相加**。桌面 JIT 不是 Android release AOT。该表支持“重复整本摘要与文档构造值得消除”，不构成移动设备节省数值的保证。

35 次浏览器都达到 ready，没有页面脚本异常或外网请求。浴缸生活原书缺失 emoji 字体声明仍记录为 font-face error 并使用回退；这是已知输入限制，不应把本轮称为所有书内字体完整通过。抽查截图确认正文和注释框可见。本轮性能探针不代替原有 132 章节 CSS／截图正确性验收。

完整数值和探针见 [调研证据索引](qa/epub-loading-2026-10-20/README.md)。

## 5. 建议的实施与验收顺序

| 阶段 | 具体工作 | 必须保护的行为／验证 |
| --- | --- | --- |
| P0：设备基线 | 用单次 load token 记录 JSON、ZIP/摘要/目录、资源构造、字体、prepare 排队／执行、范围枚举、capture、图像解码及首帧；分别记录冷进程、热重开、跳目录、跨章、旋转 | 用真实首帧信号，不能用 UI 自动化脚本总耗时或 ReaderLoaded 代替；日志只含计时、摘要和索引 |
| P1：可见页优先 | 当前跨页可显示后立即发布；非可见前后章转后台，前台选页／截图优先于预取；先修双页预热起点对齐 | 当前双页可能跨章，必要的右叶仍要准备；保留前缀奇偶、窗口 token、取消／过期结果保护，不显示错书或空页 |
| P1：归档与资源复用 | 按不可变书籍 digest/revision 保留已校验 ZIP 目录与章节惰性文档，评估常驻解析 worker；默认字体、引擎、原书资源按摘要共享，避免每章重传字库 | 不移除 CRC、路径限制、解压预算；书籍删除／替换必须失效；缓存有内存／磁盘字节上限，不把全书常驻当默认 |
| P2：会话与首屏缓存 | 同一本同版式目录跳转优先复用尚存会话；重开可先读取经过验证的章节资源／布局索引。布局与页图分开失效、分别预算 | 缓存键至少覆盖书／章片段与 endHref、解析/引擎版本、字体摘要、视口/缩放/排版参数；页图另覆盖 DPR、配色／纸张。颜色可能影响原 CSS，不默认认定改主题可沿用布局 |
| P2：延后范围枚举 | 保留字体／必需图片稳定后的当前布局，先收集实际可见页和邻近位置；剩余范围低优先补齐。进度不再阻塞首屏 | 保留 epubOffset 兼容、精确恢复、ruby、绝对定位空范围补偿、跨章／跨页选择；用先前 CSS 样本对照，不能只检查页数 |
| P2：资源按需服务 | 将章与共享资源按受控本地 URL 取用，比较原方案每章打包资源 Map 的峰值和传输量；若保留 PNG，评估轮询只在 ready 后取完整元数据 | 原书脚本继续禁用、网络继续隔离，路径只允许该书受管资源；不以共享整个用户目录换速度 |
| P3：显示链路原型 | 对同一本书比较“WebView 直接呈现 DOM＋普通分页／滚动”与“隐藏 WebView→PNG→Flutter”；本地 EPUB 已取消 curl，直接显示具备评估价值 | 只做隔离原型，验证横屏双页、整书无缝、音量键、目录锚点、字体/主题、链接/脚注、辅助阅读、Android 平台视图手势；测实后再决定是否替换。在线书源和仿真翻页不随之改动 |

P1 不应提前绑定一个未经测试的“百毫秒打开”承诺。先在同一台 Android 设备以同样样本、字体及屏幕设置对比，每场景至少 20 次，分别报告冷／热中位数和 P95、峰值内存。验收重点是热重开不再重复昂贵工作、普通翻页不排队等后台任务、跨章不出现额外按钮或加载页，同时原书样式和恢复位置不退化。

最小回归场景：短章邻接大章／插图页、连续快速翻动后反向、奇数位置双页恢复、任意目录锚点、末页跨章、旋转、换字体／字号／主题、后台回收后恢复、取消加载后立刻打开另一本、删除书后旧任务返回。仍需保留本地 EPUB 不启用仿真翻页、在线书源不受影响的约束。

本轮到此完成调研；以上优化和设备基线插桩均未实施。

后续实施已单独记录在 [build72整合验收](qa/epub-loading-fix4-2026-10/INTEGRATION.md)。本研究保留当时的基线与建议，后续实际完成范围和限制以整合记录为准。
