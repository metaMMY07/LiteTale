# 成熟 EPUB 阅读器的响应链路：外部参考核验

2026-10-20。只读官方资料与公开源码；没有运行、安装、构建任何参考阅读器，没有上传本地 EPUB，没有修改生产代码。各引用为本次读取的固定快照，研究 HEAD 不等于推荐稳定版本。本文只负责外部参考，LiteTale 当前链路的实际瓶颈由主研究另外定位。

## 可采纳的结论

1. **缓存分层，而非统称“缓存”**：Calibre 可证实把昂贵的书籍解包／转换结果保存到磁盘，WebView 通过逐资源 URL 读取；这不是保存好所有字号下的页面。Readium Swift 另外缓存可读取的资源对象和有限数量的已加载 view，并在 CSS 改变时只驱逐注入过 CSS 的 HTML。LiteTale 可以分别考虑原 ZIP／已规范化资源、章节 DOM／排版会话、可见页面显示结果，不要因为换主题就重新解包图片。
2. **有界、方向性、先当前后相邻**：Readium Swift 明确先载入当前 view，再顺序向前阅读方向预载、最后预载反方向；默认预算是前 2／后 6 个 `Publication.positionList` 位置。不是 2／6 章、物理页，也不是严格字节预算；以整资源为单位时，大章能一次超过剩余位置预算。
3. **资源生命周期比“整本放内存”更值得学**：Foliate 依赖图按 href 复用 Blob URL，引用计数归零后撤销 URL，切章成功后 unload 旧章。上游 paginator 中没有核实到相邻章预排版；不能说“换成 Foliate 自带预加载就会快”。
4. **Flow 是可读源码对照，但不是移动端有界预取范本**：其应用会并行载入所有章节 DOM；打包的 epub.js 还会在 `book.opened` 完成前生成全部非 HTML 资源的 Blob URL。这个设计有搜索／进度用途，不能据此推断首屏快，更不宜照搬到手机。
5. **Apple Books／Google Play Books／Reasily／Starrea 的流畅不能拿来反推内部缓存结构**。前三者有官方可验证的导入、离线或 WebView 事实；Starrea 已确认是微软商店的具体 Windows 产品，但未找到官方源码。没有统一设备、相同 EPUB、冷／热状态与字体条件的测量，不能排性能名次。

## 固定源码身份

| 项目 | 本轮读取快照 | 身份／边界 |
| --- | --- | --- |
| Calibre | `dc29097d6ef22d32e5af85ce0d822cc7c08a64ea` | 官方仓库 HEAD，提交时间 2026-10-20T04:52:21Z；桌面 Qt WebEngine viewer，GPLv3 源文件 |
| Flow | `36f3cc7c4581f62ff6d72b75641c674020bb1e9f` | `pacexy/flow` 官方仓库 HEAD，提交时间 2026-03-28T00:18:30Z；浏览器应用，仓库 AGPL-3.0；自带 epub.js 副本，不能拿上游 HEAD 代替 |
| Foliate.js | `78914aef4466eb960965702401634c2cb348e9b1` | 延续已有 CSS 研究固定快照；MIT |
| Readium Swift | `02c488f0a98694ed01d14b6225d0c077f76f15d3` | 延续已有研究 HEAD；BSD-3-Clause；该快照含 4.0 alpha 开发，不能把它当稳定版本推荐 |
| Readium Kotlin | `89b96c20c447d0aec17db57a06456b7decffde4c` | 延续已有研究 HEAD；只补查逐资源 WebView 接线，没有证明预取数量 |

Calibre／Flow HEAD 同时用 `git ls-remote … HEAD` 和 GitHub 官方 commits API 核验。没有克隆、执行仓库构建或安装依赖。

## Calibre：可复用的转换缓存及逐资源加载

官方项目是 [kovidgoyal/calibre](https://github.com/kovidgoyal/calibre)，不是 Calibre-Web。官方[开发文档](https://manual.calibre-ebook.com/develop.html)指向 `gui2.viewer`；官方 [4.0 说明](https://calibre-ebook.com/new-in/thirteen)说明桌面 viewer 与浏览器 viewer 共享代码，Qt WebEngine 替代 Qt WebKit。

### 真正的缓存键、失效与清理

[`convert_book.py:31`](https://github.com/kovidgoyal/calibre/blob/dc29097d6ef22d32e5af85ce0d822cc7c08a64ea/src/calibre/gui2/viewer/convert_book.py#L31) 的磁盘目录是 `cache_dir()/ev2`。`book_hash()` 是以下 JSON 元组的 SHA-1：`normcase(abspath(path)), size, mtime, RENDER_VERSION, VIEWER_VERSION`。所以这是一把由路径／stat／转换器版本形成的键，**不是 EPUB 内容摘要**；路径变更也形成另一把键，保持同路径同 size／mtime 的改写不由此键检测。LiteTale 已有原书摘要身份，不建议退回只靠 mtime。

[`prepare_book():228`](https://github.com/kovidgoyal/calibre/blob/dc29097d6ef22d32e5af85ce0d822cc7c08a64ea/src/calibre/gui2/viewer/convert_book.py#L228) 只复用 `finished`，命中即更新 `atime`；`force=True` 强制重建。未完成转换先写 `working` 元数据、在临时目录产物完成后改名至 finished 目录。`metadata.json` 有文件锁，转换本身在锁外执行；**不能称为同键未完成任务合并**，代码会忽略 working 实例后再建立实例。

[`expire_cache_and_temp():108`](https://github.com/kovidgoyal/calibre/blob/dc29097d6ef22d32e5af85ce0d822cc7c08a64ea/src/calibre/gui2/viewer/convert_book.py#L108) 默认按最近访问 30 天过期，在新转换完成后触发清理，普通清理至多每天一次；不是独立定时器。同一原书路径的多个 finished 版本保留最近访问者。旧临时目录按一天清理。这里未发现一个总字节上限，记录 `cache_size` 也不代表有按字节驱逐。

另有明确的 [`update_book():286`](https://github.com/kovidgoyal/calibre/blob/dc29097d6ef22d32e5af85ce0d822cc7c08a64ea/src/calibre/gui2/viewer/convert_book.py#L286) 受控更新路径：调用方提供旧 stat 后，可以将 finished 实例迁至新 stat 对应键，并按 `name_data_map` 更新已知资源而不重跑转换。不能把“任何 size／mtime 改变都必然全书重建”写成无例外规则。

### 冷开与热开不是同一成本

[`create_worker()/do_convert():168`](https://github.com/kovidgoyal/calibre/blob/dc29097d6ef22d32e5af85ce0d822cc7c08a64ea/src/calibre/gui2/viewer/convert_book.py#L168) 保留预热子进程，取用后再启动下一个预热 worker。它减少进程启动成本，不是章节预取。`running_workers` 列表也不能读成固定一个并发任务。

[`render_book.py:538`](https://github.com/kovidgoyal/calibre/blob/dc29097d6ef22d32e5af85ce0d822cc7c08a64ea/src/calibre/srv/render_book.py#L538)、[643](https://github.com/kovidgoyal/calibre/blob/dc29097d6ef22d32e5af85ce0d822cc7c08a64ea/src/calibre/srv/render_book.py#L643) 会先处理全书需转换的 HTML／CSS／SVG／SMIL，写 manifest 与转换结果；不是“冷开只解析第一章”。[`calculate_number_of_workers():145`](https://github.com/kovidgoyal/calibre/blob/dc29097d6ef22d32e5af85ce0d822cc7c08a64ea/src/calibre/library/page_count.py#L145) 上限取 CPU 数与需处理资源数的小者，调用方可再限制；不足 3 个资源或总量小于 128 KiB 时串行。完成后重开相同书可跳过这些工作。

### 资源 URL 与运行期排版

桌面 [`render_for_viewer():850`](https://github.com/kovidgoyal/calibre/blob/dc29097d6ef22d32e5af85ce0d822cc7c08a64ea/src/calibre/srv/render_book.py#L850) 设置 `virtualize_resources=False`；不能把浏览器模式的整套 Blob URL 虚拟化误写为桌面链路。桌面 [`UrlSchemeHandler:160`](https://github.com/kovidgoyal/calibre/blob/dc29097d6ef22d32e5af85ce0d822cc7c08a64ea/src/calibre/gui2/viewer/web_view.py#L160) 通过自定义 scheme 的 `book/<name>` 从准备好的目录逐资源读取，返回相应 MIME；[`viewer-main.pyj:62`](https://github.com/kovidgoyal/calibre/blob/dc29097d6ef22d32e5af85ce0d822cc7c08a64ea/src/pyj/viewer-main.pyj#L62) 分开拿 manifest 和书内文件。可借鉴“平台资源处理器提供本地 URL”，而不是把整本书以长字符串经 Flutter bridge 反复传输。

共享 [`load_resources():28`](https://github.com/kovidgoyal/calibre/blob/dc29097d6ef22d32e5af85ce0d822cc7c08a64ea/src/pyj/read_book/resources.pyj#L28) 以当前 root 开始处理依赖、可复用上一轮相同名字的数据；该函数逐项串行加载，结束清掉旧映射并交付本章数据。浏览器虚拟化分支会建 Blob URL，iframe 在 [`display():338`](https://github.com/kovidgoyal/calibre/blob/dc29097d6ef22d32e5af85ce0d822cc7c08a64ea/src/pyj/read_book/iframe.pyj#L338) 撤销上一轮 URL。不要把这称为有 LRU 的全书页面缓存。

[`anchor_visibility.pyj:8`](https://github.com/kovidgoyal/calibre/blob/dc29097d6ef22d32e5af85ce0d822cc7c08a64ea/src/pyj/read_book/anchor_visibility.pyj#L8) 的锚点坐标缓存以当前 layout mode／viewport 宽高为有效条件，并在 iframe 重排／字号／列数改变链路清理。适合参考“缓存跟排版版本走”，不是 CFI 本身失效。所查主链路未找到可证明的相邻章节预排版窗口或可跨进程持久复用的已排版页面。

## Flow：本地文件持久化与两处全书提前工作

官方项目 [pacexy/flow](https://github.com/pacexy/flow) 由 README 的 `flowoss.com` 身份和源码仓库交叉确认。不要与新出现的 Android FlowReader 或其他 Flow fork 混同。

[`db.ts:37`](https://github.com/pacexy/flow/blob/36f3cc7c4581f62ff6d72b75641c674020bb1e9f/apps/reader/src/db.ts#L37) 用 Dexie／IndexedDB 保存 `files`、`covers`、`books`（数据库名 `re-reader`）。[`file.ts:9`](https://github.com/pacexy/flow/blob/36f3cc7c4581f62ff6d72b75641c674020bb1e9f/apps/reader/src/file.ts#L9) 每次 `file.arrayBuffer()` 后建立 epub.js Book；导入书籍 UUID 作 id，重复导入按文件名找旧记录，`db.ts` 还留着“用文件 hash 作 id”的 TODO。不是“导入时已经缓存全部排版结果”。

[`BookTab.render():331`](https://github.com/pacexy/flow/blob/36f3cc7c4581f62ff6d72b75641c674020bb1e9f/apps/reader/src/models/reader.ts#L331) 读取本地原文件后，在 spine 就绪时 `sections.map(s.load(...))`／`Promise.all` 载入全书章节 DOM，计算各章文本长度、图像和导航关系。没有按相邻章／字节／并发数限额，也没有在这一链路见逐章 unload。这些数据被搜索和进度计算使用。搜索放在 `requestIdleCallback`，但其中一次同步遍历所有已加载章节，不能等同后台线程或自动分片计算。

Flow 自带的 epub.js [`book.js:488`](https://github.com/pacexy/flow/blob/36f3cc7c4581f62ff6d72b75641c674020bb1e9f/packages/epubjs/src/book.js#L488) 对 archive 默认 `blobUrl`；先生成 replacements、替换 CSS 后才 resolve `book.opened`。[`resources.js:57`](https://github.com/pacexy/flow/blob/36f3cc7c4581f62ff6d72b75641c674020bb1e9f/packages/epubjs/src/resources.js#L57) 的 assets 是所有非 HTML manifest 项，[`replacements():133`](https://github.com/pacexy/flow/blob/36f3cc7c4581f62ff6d72b75641c674020bb1e9f/packages/epubjs/src/resources.js#L133) 对所有这些项 `map(createUrl)`／`Promise.all`。[`rendition.js:146`](https://github.com/pacexy/flow/blob/36f3cc7c4581f62ff6d72b75641c674020bb1e9f/packages/epubjs/src/rendition.js#L146) 渲染队列等待 `book.opened`。所以图像／字体很多的书存在首屏前全资产转换工作；**这是源码推导的成本点，未作计时 benchmark**。

[`archive.js:179`](https://github.com/pacexy/flow/blob/36f3cc7c4581f62ff6d72b75641c674020bb1e9f/packages/epubjs/src/archive.js#L179) 在单 Book 对象内以 archive URL 为键存 `urlCache[url]`，缓存命中复用 Blob URL；没有 LRU／总字节预算。`Section.load()` 可复用已持有的 DOM，[`section.js:336`](https://github.com/pacexy/flow/blob/36f3cc7c4581f62ff6d72b75641c674020bb1e9f/packages/epubjs/src/section.js#L336) 提供 unload 清 DOM，但应用 render 中的全书列表没有调用它。

[`rendition.js:50`](https://github.com/pacexy/flow/blob/36f3cc7c4581f62ff6d72b75641c674020bb1e9f/packages/epubjs/src/rendition.js#L50) 默认 manager 是 `default`，不是 continuous。默认 [`manager.next():469`](https://github.com/pacexy/flow/blob/36f3cc7c4581f62ff6d72b75641c674020bb1e9f/packages/epubjs/src/managers/default/index.js#L469) 章内移动滚动位置，边界才清 view、建立下一章；这条链路没有证明已有下一章排好版。全书 DOM 预载与相邻页面预排版不能混为一谈。

## Readium Swift：资源缓存和视图预取的明确预算

[`EPUBNavigatorViewController.Configuration:98`](https://github.com/readium/swift-toolkit/blob/02c488f0a98694ed01d14b6225d0c077f76f15d3/Sources/Navigator/EPUB/EPUBNavigatorViewController.swift#L98) 的默认前 2／后 6 个 position；没有 position list 时实际设为 0。[`PaginationView:219`](https://github.com/readium/swift-toolkit/blob/02c488f0a98694ed01d14b6225d0c077f76f15d3/Sources/Navigator/Toolkit/PaginationView.swift#L219) 排序为当前→阅读前方→后方，窗口外移除 view；[239](https://github.com/readium/swift-toolkit/blob/02c488f0a98694ed01d14b6225d0c077f76f15d3/Sources/Navigator/Toolkit/PaginationView.swift#L239) 替换加载任务并 `await view.go` 后才取下一个，因此是顺序加载队列；[278](https://github.com/readium/swift-toolkit/blob/02c488f0a98694ed01d14b6225d0c077f76f15d3/Sources/Navigator/Toolkit/PaginationView.swift#L278) 用每个 view 的 positionCount 扣预算。

[`WebViewServer.swift:108`](https://github.com/readium/swift-toolkit/blob/02c488f0a98694ed01d14b6225d0c077f76f15d3/Sources/Navigator/EPUB/WebViewServer.swift#L108) 是 WKURLSchemeHandler 的资源对象缓存，以 publication-relative URL 为键；[196-206](https://github.com/readium/swift-toolkit/blob/02c488f0a98694ed01d14b6225d0c077f76f15d3/Sources/Navigator/EPUB/WebViewServer.swift#L196) 给每个新对象加 256 KiB read-ahead buffering，避免 ZIP 压缩资源每次从 offset 0 解压。[`BoundedResourceCache:357`](https://github.com/readium/swift-toolkit/blob/02c488f0a98694ed01d14b6225d0c077f76f15d3/Sources/Navigator/EPUB/WebViewServer.swift#L357) 是容量 **8 个资源对象的 FIFO**，不是 LRU。256 KiB×8 不等于整个阅读器的 2 MiB 硬内存上限；完整响应、DOM、字体和图片解码不在这个算式中。支持 range 请求、取消平台已停止的 URL task，避免迟到回调写入已结束任务。

[`EPUBNavigatorViewModel.updateCSS():344`](https://github.com/readium/swift-toolkit/blob/02c488f0a98694ed01d14b6225d0c077f76f15d3/Sources/Navigator/EPUB/EPUBNavigatorViewModel.swift#L344) 改 CSS 时逐出 HTML 缓存，因为已注入旧 CSS；图片／音频保留。可借鉴“按受影响资源类型失效”，但不能用这把资源缓存键替代字号／viewport／字体状态的页面缓存键。

Android 则有官方[迁移指南](https://readium.org/kotlin-toolkit/2.4.0/migration-guide/#removing-the-http-server)说明 EPUB 已不依赖本地 HTTP server，应用资产可由 `https://readium/assets/` 暴露。所查 Kotlin `EpubNavigatorFragment`／ViewModel 通过 `shouldInterceptRequest` 提供 publication resource。本轮没有从这些文件证明可配置的具体前后预取预算，不把 Swift 数值写成 Android 通用配置。

## Foliate：依赖引用计数，而非全部资源常驻

固定快照 [`Loader:706`](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/epub.js#L706) 保存 href→Blob URL、父子依赖及引用计数；[`loadItem():763`](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/epub.js#L763) 命中复用，HTML／CSS／SVG 递归替换需要的资源；[`unref():747`](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/epub.js#L747) 归零撤销 URL 并递归释放子依赖。这是按章节生命周期控制资源，不是按总字节做 LRU。共享 CSS 若引用多字库／背景，仍会带入这些依赖，不能说按可见字形精确加载。

[`paginator.js:1006`](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/paginator.js#L1006) 在切新章节后 unload 旧章节，销毁当前 view 时也 unload 当前章节。没核实到这个版本自带相邻两章已排好版的离屏窗口；若 LiteTale 需要，应在自己的调度层设计，并保留 href／字体／viewport／样式代数一致性。

## 闭源／官方实现未公开的四个产品

| 项目 | 可由官方确认 | 本轮不能证实 |
| --- | --- | --- |
| Apple Books | [Mac 导入指南](https://support.apple.com/en-gb/guide/books/ibkseed72068/mac)允许导入外部 EPUB，并可拖放入库；官方[下载指南](https://support.apple.com/en-lamr/guide/books/ibks888f2d84/mac)说明下载后离线可访问 | 章节预取数量、排版缓存键、内部 WebKit 资源协议、首屏时间；没有官方实现源码证据 |
| Google Play Books | [上传指南](https://support.google.com/googleplay/answer/11012086?hl=en)明确自有 EPUB 上传帐号库；[离线指南](https://support.google.com/googleplay/answer/16914689?hl=en-GB)允许移动端下载离线、显示下载标记；[阅读指南](https://support.google.com/googleplay/answer/185545?co=GENIE.Platform%3DAndroid&hl=en)区分 fixed 原始页与 flowing text | 不等于直接读取任意本地 ZIP 的同一链路；内部服务器预处理、客户端排版缓存和预取不可由帮助页推定；没有速度基准 |
| Reasily | [2020 官方内存 FAQ](https://reasily.blogspot.com/2020/04/faq-why-is-memory-usage-so-high-how-to.html)确认 Android WebView／Chrome 呈现 EPUB，多书同时打开更占内存、关书释放；[2019 导入 FAQ](https://reasily.blogspot.com/2019/04/faq-how-to-import-books-without-copying.html)区分引用原文件和复制到私有存储；[官方首页](https://reasily.blogspot.com/)另有 2021 Android 11 路径权限说明 | 没有官方源码、预取预算或缓存键；2019 的直接路径读取说明有 Android 11 限制，不能原样当现代 SAF 实现建议；不能由 WebView 推论所有章常驻 |
| Starrea | [微软商店官方产品](https://apps.microsoft.com/detail/9nk7hz90b3s6?hl=en-US&gl=US)，产品 id `9NK7HZ90B3S6`，当前结构化 JSON-LD 作者 `Starry Apps`，是 Windows EPUB reader；官方产品描述列分组、文件夹同步、弹注、图片书模式、多标签 | 搜索没有找到官方 GitHub／源码仓库或公开缓存实现；不是 Staread 小说平台，也不是 Readest。不能因第三方目录写 OSS 就认定其开源；“一秒打开”等用户评价不是 benchmark |

微软商店网页的 web 文本提取仅返回需要 JavaScript；本轮通过同一官方页面 HTML 的 JSON-LD 与内嵌产品 JSON 只读核对了名称／publisher／功能描述。没有下载应用包或进行二进制分析。

## 研究缺口

- 没有相同样本、相同硬件的跨阅读器冷／热开与翻章时延测量；不提供性能排名。
- Calibre 的缓存命中和 worker 机制只由源码核验，没运行 Calibre。Flow 的全资产成本是源码链路推断，没测其生产站时间。
- 没有证实 Apple／Google／Reasily／Starrea 的内部章节预取或页面缓存策略。Starrea 未找到官方源码不等于形式上证明绝无源码。
- Readium Swift 的资源 FIFO 和位置预算是该固定快照的事实，不直接证明 LiteTale 当前 Android 引擎采用相同机制，也不构成换 SDK 的性能保证。

