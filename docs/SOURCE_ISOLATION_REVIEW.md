# Source isolation review

审查范围为第三书源 `SourceId.lnovel` 接入相关的 Dart 代码，重点检查书籍 ID 路由、轻书架/Wenku8 串源、收藏和搜索历史、重启后的书源选择，以及切源时仍在进行的异步请求。没有修改生产代码，也没有构建 APK。

## 结论

书籍 ID 前缀目前能把三类书籍区分开：无前缀继续表示 Wenku8，`lns:` 表示轻书架，`lnv:` 表示轻小说百科。`source_api.dart` 的详情、目录、章节、收藏和非 Wenku8 搜索历史也按这个前缀或按独立的本地存储键路由。`LNovelSource` 的网络适配器只向 `lnovel.tw` 发请求；对应的隔离测试见 [source_isolation_review_test.dart](/D:/Projects/LiteTale/test/source_isolation_review_test.dart)。

初审发现的搜索切源竞态和书源选择持久化缺陷已经修复；历史删除的旧状态写回问题也已修复。仍有两个异步边界需要后续处理：HTML 阅读器没有并发请求代号，以及清空共享阅读历史和详情页刷新没有完整的源/请求快照。

## 缺陷与建议

### 已修复：搜索页会把旧书源的异步结果绘制到新书源页面

位置：[lib/pages/search_page.dart](/D:/Projects/LiteTale/lib/pages/search_page.dart:52)、[lib/pages/search_page.dart](/D:/Projects/LiteTale/lib/pages/search_page.dart:79)、[lib/pages/search_page.dart](/D:/Projects/LiteTale/lib/pages/search_page.dart:134)。

`SearchPage` 现在监听 `activeSource` 和 `sourceRevision`。源变化时会递增 `_request`、清空输入、结果和历史；历史加载还保存源与版本快照，晚到的结果只有在快照仍匹配时才会写入。原有的 pending search 隔离测试已通过，旧请求不会再把 `lnv:` 结果绘制到新书源页面。

仍需注意：请求本身没有取消，只是通过请求代号丢弃晚到结果；这对当前 UI 已足够，但会继续占用网络请求直到服务端返回或超时。

### 已修复：书源选择先改内存，保存失败后不会回滚

位置：[lib/sources/source_api.dart](/D:/Projects/LiteTale/lib/sources/source_api.dart:76)。

`selectSource` 现在在串行队列中先成功写入 `litetale.active_source`，再发布 `activeSource.value`。数据库写入失败时不会发布新源，设置页和首页也不会先切换后在重启时回退。

串行队列也保留了快速连续切换的写入顺序，最后一次成功保存的选择会在重启时由 `loadSourceSelection` 恢复。

### 部分修复：共享阅读历史的旧页面操作没有源快照

位置：[lib/pages/home/history_cubit.dart](/D:/Projects/LiteTale/lib/pages/home/history_cubit.dart:39)、[lib/pages/home/history_page.dart](/D:/Projects/LiteTale/lib/pages/home/history_page.dart:40)、[lib/pages/novel/novel_info_cubit.dart](/D:/Projects/LiteTale/lib/pages/novel/novel_info_cubit.dart:57)。

`HistoryCubit.deleteHistory` 现在保存删除开始时的请求代号，并确认目标仍在原始历史列表中；底层删除完成后只有在请求代号未变化、Cubit 仍打开且状态仍为 `HistoryLoaded` 时才会强转状态并发射新列表。切源触发新的 `load` 后，旧删除不会再造成错误强转或覆盖新源历史。历史卡片的图片也按记录 ID 的源前缀选择图片请求策略。

仍遗留两处边界：`source_api.dart:168` 的 `deleteAllHistory` 在异步读取源过滤结果后逐条删除，没有保存源版本；`NovelInfoCubit.loadHistory` 也没有请求代号。由于记录 ID 带有 `lns:`/`lnv:` 前缀，正常删除仍不会命中另一书源，但切源期间的清空操作和详情页晚到历史可能产生旧页面语义。建议为清空、详情历史加载和底层删除 API 传入源/请求快照。

### P2：读者 HTML 模式没有并发请求代号

位置：[lib/pages/novel/html_reader_cubit.dart](/D:/Projects/LiteTale/lib/pages/novel/html_reader_cubit.dart:175)。

普通读者使用 `_request` 丢弃旧章节结果，而 `HtmlReaderCubit.loadChapter` 没有同类保护。快速切换章节时，先发出的章节可能在后发章节之后完成，并覆盖新章节状态；两次调用还都会写共享阅读历史。请求本身仍按 `aid` 的源前缀路由，所以这更像异步状态污染，但在切源期间保留旧阅读路由时会放大问题。

建议为 HTML 读者增加递增请求代号，并在正文解析和历史写入前后检查代号、Cubit 状态及书籍源版本。

## 已确认的隔离点

- [lib/sources/book_source.dart](/D:/Projects/LiteTale/lib/sources/book_source.dart:15) 的 `sourceOf` 对 `42`、`lns:42`、`lnv:42` 返回三个不同书源；收藏键和本地书架 ID 也分别使用 `lns`、`lnovel` 前缀。
- [lib/sources/source_api.dart](/D:/Projects/LiteTale/lib/sources/source_api.dart:89) 的详情和章节请求按书籍 ID 选源，因此从书架打开书籍时不会因为当前选中的书源变化而改走另一适配器。
- [lib/sources/source_api.dart](/D:/Projects/LiteTale/lib/sources/source_api.dart:107) 对非 Wenku8 搜索历史使用每个源独立的属性键；轻书架是 `litetale.lns.search_history`，轻小说百科是 `litetale.lnovel.search_history`。
- [lib/sources/source_api.dart](/D:/Projects/LiteTale/lib/sources/source_api.dart:204) 对本地收藏使用 `lns:local` 和 `lnovel:local` 两个不同书架 ID；`addBookshelf`/`deleteBookcase` 再按书籍 ID 前缀选择存储键。
- [lib/widgets/cached_image.dart](/D:/Projects/LiteTale/lib/widgets/cached_image.dart:10) 将 `SourceId` 纳入图片 Provider 的相等性和哈希值，且轻小说百科图片使用 `LNovelSource.headers`，不会因当前全局源变化而改用轻书架 Referer。
- [lib/pages/shelf_catalog_page.dart](/D:/Projects/LiteTale/lib/pages/shelf_catalog_page.dart:31) 保存了页面创建时的源并使用 `_request` 丢弃销毁或重试后的旧结果；这一路径已有比搜索页完整的异步保护。
- [lib/pages/home_page.dart](/D:/Projects/LiteTale/lib/pages/home_page.dart:30) 在切源时刷新书架和历史，且 `BookshelfCubit`、`HistoryCubit` 各自有请求代号；`HistoryCubit` 的单条删除现在也会丢弃切源后的晚到结果，HTML 读者并发保护仍待补齐。

## 验证结果与限制

已使用 `D:/CodexToolchains/flutter-3.29.3/flutter/bin/flutter.bat test test/source_isolation_review_test.dart`（`PUB_CACHE=D:/CodexToolchains/pub-cache`）运行，5 项全部通过，包括切源期间的 pending search 隔离断言。`flutter analyze test/source_isolation_review_test.dart` 也通过。该测试没有调用 Rust API，因此不代表带真实数据库的收藏、搜索历史和阅读历史流程已完成原生库验证；未构建 APK。主代理另报全量测试为 74 passed、2 skipped。


## 主代理整合判定（2026-09-22）

已修复并复测上述搜索、选择持久化、历史删除回写问题。对清空历史，`listReadingHistory` 在入口保存源快照，后续删除的是已经筛选出的固定书籍 ID；切换全局源不会把删除目标改成新源。已打开详情按自身书籍 ID 查询历史也是既定设计，不应因发现源改变而改查另一源。重复刷新历史的时序和 HTML 快速换章请求代号仍可单独改进，本轮没有将它们改为跟随 activeSource。
