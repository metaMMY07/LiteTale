# P：阅读分页有界缓存

> 主代理最终整合：ReaderCubit 已接入此缓存；滚动正文改为 ListView.builder，自动滚动改为按帧时间驱动的 Ticker；进度采用 H3 的前缀索引和有序合并。最终全量 Flutter 325 项通过、6 项可选联网跳过，29 目标静态分析无问题；安装版公开书源双页及点击/滑动/返回通过。以下“等待接线”属于原始 worker 报告，最终结果见 INTEGRATION.md。未取得物理 ARM64/120Hz 帧耗时或输入延迟，不能宣称达到 120fps。

日期：2026-10-13  
工程：`D:/Projects/LiteTale`

## 实现

新增 `lib/services/reader_pagination_cache.dart`，只包装现有 `paginateReaderContent`，不改原分页算法、ReaderCubit、字体、锚点或翻页组件。`ReaderPaginationCache.instance.paginate(...)` 接收稳定 `sourceId`、`bookId`、`chapterId`、账号/源会话 `sessionGeneration`、全文内容、有效 `canvasWidth`/`canvasHeight`、字号、段距、行距、字体族、`TextScaler`、粗体标志和算法版本。`readerHanLocale` 在同步分页前从原有全局偏好读取并同时参与缓存键；分页 typography 使用同一全局值。

缓存键对内容做完整字符串相等比较，不依赖散列值作为判等。`TextScaler` 使用对象相等/身份及其 `hashCode`，不以 `scale(1)` 代替非线性缩放输入。导入字体的 family 值保留现有摘要，因此字体内容变化也会 miss。命中会提升 LRU 顺序并返回同一不可变 `List<ReaderPage>`。

默认最多保留 3 项，所有条目输入内容与输出页文本累计最多 1,000,000 code units；超过剩余总预算的条目仍调用原分页器、返回不可变页面，但不保留。这个 code-unit 计数用于控制保留文本规模，不是总内存硬限制；Dart 字符串之外还存在 page、map、键及其他运行时对象开销。缓存参数可配置，compute 可注入以验证命中确实避免重排。

## 定向验证

工具链：Flutter 3.29.3，Pub cache 指向 `D:/CodexToolchains/pub-cache`。

- `D:\CodexToolchains\flutter-3.29.3\flutter\bin\dart.bat format lib/services/reader_pagination_cache.dart test/reader_pagination_cache_test.dart`：通过，格式化两个新增 Dart 文件。
- `$env:PUB_CACHE='D:\CodexToolchains\pub-cache'; D:\CodexToolchains\flutter-3.29.3\flutter\bin\flutter.bat test --no-pub test/reader_pagination_cache_test.dart`：6 项通过。覆盖精确命中/列表身份与不可变性、来源/书本/章节/会话/完整内容、字体/字号/行距/段距、有效宽高/旋转、粗体、算法版本、locale、同 `scale(1)` 但非线性行为不同的 TextScaler、LRU 与累计预算淘汰、超预算条目不缓存。
- `$env:PUB_CACHE='D:\CodexToolchains\pub-cache'; D:\CodexToolchains\flutter-3.29.3\flutter\bin\flutter.bat analyze lib/services/reader_pagination_cache.dart test/reader_pagination_cache_test.dart`：通过，`No issues found!`。
- 定向测试内的本地长章冷/热样本：7,439 code units、32 页；冷计算 60,346 μs，命中 29 μs（本次本机单次观察值，非稳定基准，不能代表真实设备帧率或 120Hz 达标）。

本任务没有改 pubspec 或依赖锁文件。没有运行全量测试、连接 reader 页面后的集成测试、物理设备性能测试。

## 接线 API

主代理可在现有 `_paginateContent` 的分页调用处改用：

```dart
final pages = ReaderPaginationCache.instance.paginate(
  sourceId: sourceOf(aid).name,
  bookId: aid,
  chapterId: cid,
  sessionGeneration: session,
  content: content,
  canvasWidth: layout.contentWidth,
  canvasHeight: layout.contentHeight,
  fontSize: fontSize,
  paragraphSpacing: paragraphSpacing,
  lineHeight: lineHeight,
  fontFamily: fontFamily,
  textScaler: layout.textScaler,
  boldText: layout.boldText,
);
```

其中 `sourceId` 必须是稳定书源标识；`sessionGeneration` 传该阅读上下文捕获的当前会话代数。有效尺寸应来自已有 `ReaderViewportLayout`。服务内部捕获 `readerHanLocale`，不需要也不应重复从调用方传入。

## 桥复核

- 实际改动：新增 `lib/services/reader_pagination_cache.dart`、`test/reader_pagination_cache_test.dart`、本报告；未改现有 reader/paginator/字体/翻页文件或 FRB 生成文件。
- 检查结果：两个新增 Dart 文件格式化通过；分页缓存定向测试 6/6 通过；两文件静态分析无问题；本地冷/热样本如上。
- 失败/未测：没有发生本任务定向检查失败。未运行 ReaderCubit 接线后的集成回归或真机测试；这项优化目前只有缓存服务，等待主代理接线。
- 风险/主代理需复核项：1,000,000 code units 限制保留文本规模，不是内存硬上限；cache singleton 的命中收益依赖调用方传稳定 source/book/chapter 身份、正确 session generation 与有效布局尺寸。长章仍需正常同步计算，只是不进入缓存。算法实现改变且影响分页边界时应递增 `readerPaginationAlgorithmVersion`。本机热命中时间不得作为 120Hz/真机结论。
