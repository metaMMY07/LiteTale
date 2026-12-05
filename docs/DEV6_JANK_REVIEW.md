# dev.6 动画与滚动性能只读审查

日期：2026-09-24  
分支：`feat/expressive-sources`  
SDK：`D:\CodexToolchains\flutter-3.29.3\flutter`

本审查只做源码和 Flutter 3.29.3 SDK 对照，没有构建 APK、连接设备或声称测得帧率。下面的“P1/P2”表示优先验证和修正顺序；实际掉帧幅度需要 profile 模式 Timeline/Raster 数据确认。

## 结论

目前没有发现可以单凭静态代码判定的 P0 阻断。最可解释的总体卡顿路径是推荐页把多个 `shrinkWrap` 网格嵌在外层 `ListView` 中，再叠加卡片异步原图解码和 200ms `AnimatedOpacity`；这三项会同时放大滚动时的布局、解码和合成工作。阅读器还有一次明显的页面级重建路径，以及每次翻页同步计算历史进度的问题。

`NovelCardPressFeedback` 当前使用 `Listener` 在 pointer down 立即进入按压态，已有定向测试覆盖滚动取消、减少动画和语义；它不是当前最可能的触摸迟滞根因。当前实现没有 `AnimatedScale`，所以不能把 AnimatedScale 的行为作为本版本卡顿证据。

## 按优先级的问题

### P1：推荐页的 shrink-wrapped 网格破坏了单一滚动视口的惰性布局

证据：

- `lib/pages/home/recommend_page.dart:37-53` 使用外层 `ListView.builder`。
- `lib/pages/home/recommend_page.dart:113-135` 和 `:161-177` 又在每个区块的 `Column` 中使用 `GridView.builder(shrinkWrap: true, physics: NeverScrollableScrollPhysics())`。
- Flutter 3.29.3 `packages/flutter/lib/src/widgets/scroll_view.dart:279-282` 明确说明 shrink wrapping 比扩展到最大尺寸更昂贵，因为滚动时内容可扩缩，滚动位置变化会重新计算视口尺寸；`:423-424` 表明它使用 `ShrinkWrappingViewport`。

这些网格虽然仍调用 `itemBuilder`，但每个区块必须为外层列表提供完整的高度，不能像一个普通 `SliverGrid` 那样由同一个纵向 viewport 统一裁剪和复用。区块数量和书目数量越多，滚动时重复测量和参与布局的卡片越多；卡片中又包含 `CachedImage`、`Card` 和按压层，因此会把布局成本和图片合成成本叠在一起。

最小修正建议：把推荐页改成一个 `CustomScrollView`，区块标题用 `SliverToBoxAdapter`，每个书目区块用 `SliverPadding + SliverGrid`，保留 `RefreshIndicator` 的交互包装。若暂时不能重构，先用 profile Timeline 对比“区块数量/书目数量相同、关闭封面淡入”的滚动布局耗时，避免仅凭截图判断。

### P1：封面首次显示的 AnimatedOpacity 为每张异步封面增加中间缓冲合成

证据：

- `lib/widgets/cached_image.dart:103-127` 对异步首帧建立 `Stack`，并让 `AnimatedOpacity` 在 200ms 内从 0 变为 1。
- Flutter 3.29.3 `packages/flutter/lib/src/rendering/proxy_box.dart:862-870` 说明透明度不是 0 或 1 时必须把子树画入 intermediate buffer；`:895-897` 再次说明中间值需要昂贵的缓冲绘制。`RenderAnimatedOpacity` 在 `:1106-1107` 起始，子树存在时始终需要合成。

推荐页滚动时若多张图片在相近时间完成解码，就会同时出现多个 200ms opacity layer。每层还位于 `Card(clipBehavior: Clip.antiAlias)` 和 `Stack` 内，属于能具体解释“整体变卡”的合成路径；这里没有实际帧时间数据，因此频率和影响仍需 profile 验证。

最小修正建议：在推荐/目录卡片场景先做一次 A/B profile，保持图片和列表数据不变，只把首帧淡入改成直接显示，再比较 build/raster/显示层数。若 A/B 确认有收益，优先只对滚动卡片禁用或缩短淡入；阅读器图片当前使用自己的 `loadingBuilder`，不应把卡片淡入修正直接套到阅读器。

### P1：CachedImageProvider 忽略 Flutter 的尺寸解码回调，封面按原始分辨率解码

证据：

- `lib/widgets/cached_image.dart:18-25` 的 `loadImage` 收到 `ImageDecoderCallback decode`，但没有使用它，而是调用 `_loadAsync(key)`。
- `lib/widgets/cached_image.dart:33-55` 直接调用 `ui.instantiateImageCodec(response.bodyBytes)` 或对文件字节调用同一 API；没有 `targetWidth/targetHeight`。
- Flutter 3.29.3 `packages/flutter/lib/src/painting/image_provider.dart:204-210` 定义的 `ImageDecoderCallback` 支持 `getTargetSize`；`:545-551` 显示框架把 `PaintingBinding.instance.instantiateImageCodecWithSize` 传给 provider。当前 provider 丢弃了这条尺寸信息。
- 两种卡片在 `lib/widgets/novel_card.dart:104-111`、`lib/widgets/novel_cover_card.dart:25-31` 只给 `Image` 传显示宽度/`double.infinity`；这不会反过来限制已经按原始尺寸创建的 codec。

这会让网格封面在视觉上被缩小，但解码和缓存仍可能保留远大于卡片所需的像素，增加内存、上传和缩放绘制压力。它是代码级可证实的风险，但实际影响取决于封面源图尺寸，不能在没有 profile 的情况下给出帧率数字。

最小修正建议：让 provider 的 `_loadAsync` 接收并调用 `decode`，把 `ui.ImmutableBuffer` 和 `getTargetSize` 传入；同时把卡片的目标像素尺寸纳入 provider key/cache，或使用已验证能把尺寸传递到该 provider 的 `ResizeImage` 路径。阅读器保留较大尺寸策略，避免把网格的低分辨率策略误用于整页插图。

### P1/P2：普通分页阅读器每次 onPageChanged 都使整个 viewer 重建，并同步扫描历史进度

证据：

- `lib/pages/novel/reader_page.dart:85-121` 顶层 `BlocBuilder<ReaderCubit, ReaderState>` 在任何 `ReaderCubit` 状态变化时重新生成 `_ReaderView`；`ObjectKey(state.pages)` 只在页列表身份改变时重建 controller，因此页码变化本身不会重置 controller。
- `lib/pages/novel/reader_page.dart:343-466` 的 `_ReaderView.build` 又创建 `BlocBuilder<ReaderCubit, ReaderState>`，该 builder 返回完整的 `Scaffold`、背景、`PageView` 和控制栏；`PageView.onPageChanged` 在 `:377-382` 直接发出 Cubit 变化。
- `lib/pages/novel/reader_cubit.dart:193-200` 每次页码变化先 `emit`，随后不等待地调用 `_savePageHistory`；`:203-224` 计算历史时调用 `:319-328` 的 `_calculateCharacterCountUpToPage`，从第 0 页循环到当前页，并随后调用 Rust bridge `updateHistory`。

页码状态确实需要更新进度显示，但当前重建边界比“只更新进度/控制栏”大。长文本页再经过 `lib/pages/novel/reader_page.dart:534-598` 的三层设置 builder，`content.split("\n")` 和逐行的 `SizedBox + Text.rich` 会随该子树重建。同步累计字符扫描也会随翻页次数增长；Rust 调用本身是异步 Future，但扫描和调用发起仍在 UI isolate 的页码回调路径中。

最小修正建议：把 `PageView`/页面内容与当前页进度拆开，用 `BlocListener` 或局部 `ValueListenable` 保存/显示页码，给重型 viewer builder 增加精确的 `buildWhen`；历史进度改为节流/合并写入，并维护累计值，避免每次从第一页扫描。先在长文本和快速连续翻页场景做 profile，再决定是否需要进一步缓存文本布局。

### P2：HTML 阅读器把整章内容一次性转成 ListView.children，设置变更会重建整章

证据：

- `lib/pages/novel/html_reader_page.dart:424-497` 遍历全部 `parsedContent`，为每段文本和图片创建完整 Widget 列表。
- `lib/pages/novel/html_reader_page.dart:501-605` 叠套 Theme、字体、行高、段距、上下栏、全屏、左右 padding 等多个 `BlocBuilder`；`:539-586` 将整列作为 `ListView(children: col)`。
- `lib/pages/novel/html_reader_page.dart:160-187` 使用 `Timer.periodic` 按配置间隔反复 `jumpTo(currentScroll + config.scrollSpeed)`。这不是帧同步回调，可能与用户拖动或页面动画在同一时间竞争滚动位置。

最小修正建议：长章改用 `ListView.builder`/sliver 逐项构造，并把字体/主题设置的监听边界缩小；自动滚动改为显示帧同步或至少按滚动状态节流，用户开始拖动时暂停。先用长章、调字体、全屏和自动滚动四组 Timeline 验证。

### P2：目录分页持续把历史记录复制进同一 Grid

证据：`lib/pages/shelf_catalog_page.dart:64-70` 使用 `records: [...(more ? _page?.records ?? [] : []), ...result.records]`，`GridView.builder` 在 `:152-177` 的 `itemCount` 随加载页数持续增长。普通 Grid 本身仍是可滚动 viewport，因此这不是推荐页嵌套网格同等级的问题；风险在于列表、图片缓存和每次 `setState` 的页面重建会随用户连续加载增长。

最小修正建议：在保留分页体验的前提下限制可保留页数，或将页数据移入可增量的 sliver 状态；至少记录连续“加载更多”后的内存和 build 时间，不要先把它当作首要根因。

### P3：按压反馈会增加一次局部装饰绘制，但没有发现它造成触摸迟滞的证据

`lib/widgets/novel_card_press.dart:29-44` 在 `Listener.onPointerDown` 立即更新 `_pressed`，因此不需要等待 `InkWell` 的 tap 识别；`:50-72` 的 `InkWell` 仍负责点击、取消和语义，`:74-90` 只在释放时用 90ms `AnimatedContainer` 消退半透明色。`lib/widgets/novel_card.dart:97-144` 和 `lib/widgets/novel_cover_card.dart:16-47` 各卡片只包装一次该层。

当前没有 `AnimatedScale` 或图片变换；Flutter 3.29.3 `packages/flutter/lib/src/widgets/implicit_animations.dart:1490-1558` 的 `AnimatedScale` 默认 `filterQuality` 为 null，`packages/flutter/lib/src/widgets/transitions.dart:315-325` 也说明只有设置 filter quality 才会引入 saveLayer。本版本的按压层不应被泛化为主要掉帧原因。若 profile 显示滚动期间仍发生装饰层开销，最小验证是暂时取消释放后的 90ms 色彩消退，并保留 pointer down 的即时反馈；不要为修复滚动而删除点击取消和减少动画语义。

## 定向验证

使用 Flutter 3.29.3 执行：

- `flutter test --no-pub test/novel_card_press_test.dart`：通过，4 个测试；覆盖即时按压、滚动取消且不触发点击、减少动画、点击语义。
- 针对上述 9 个 Dart 文件执行 `flutter analyze --no-pub`：没有 error，但命令因现有 warning/info 退出码为 1，共 22 项。与本审查直接相关的项目包括 `reader_page.dart:48` 的 `avoid_print`、`html_reader_page.dart:513` 未使用的 `backgroundColor`、以及若干 Flutter API 弃用提示；这些不是已测得的帧率结论。
- 没有执行 APK 构建、profile/release 构建或设备测试。

## 建议的验证顺序

1. 推荐页保持同一数据，分别比较嵌套 shrink-wrap 网格改为 sliver、封面淡入关闭/开启、尺寸解码修正前后的 build/raster Timeline。
2. 普通阅读器用长文本快速连续翻页，观察 `PageView` 滑动期间的 build、Raster 和历史写入；验证拆分 builder 与合并历史写入。
3. HTML 阅读器用长章依次调字体、全屏、自动滚动，并记录是否出现连续 UI 线程工作。
4. 只在上述 profile 指出按压层异常时，比较 90ms 消退层开关；触摸是否“跟手”需用 down 到视觉反馈的实际设备观察，不能用静态代码或单张截图替代。
