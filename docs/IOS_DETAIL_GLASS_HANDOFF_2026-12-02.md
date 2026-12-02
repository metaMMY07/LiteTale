# iOS 详情页玻璃动作条/收藏圆钮挂载交接（2026-12-02）

## 结论

本轮修复的是详情页右上 `AppleGlassActions` 与收藏 `AppleGlassButton` 在 UIKit 平台视图创建前显示“空玻璃底座”、原生视图就绪后才出现图标的短闪。

修复方式不是延时或隐藏原生视图，而是让 Flutter 挂载占位在**第一帧就是完整控件**：动作条占位绘制与原生同等槽位的 tag / 评论 / 下载图标，收藏圆钮占位绘制真实图标（含选中时的着色）。原生视图、单一 `UiKitView` 身份、route warmup 与 ready 后 handoff 逻辑均未改。

## 根因证据层次

### 1. 用户录屏（运行时现象）

媒体：`D:/Tencent Files/3062278642/nt_qq/nt_data/Video/2026-12/Ori/e9b5bd58852b19fc1cc81ad3508ca86a.mp4`

- 容器：4941 帧、平均 47.176 fps、104.735 s、588x1280。
- 第二次进入详情时，顺序帧 `4018–4025`（按容器平均帧率约 `85.17–85.32 s`）的右上胶囊连续多帧只有浅色空底座：
  - 胶囊内 tag / 评论 / 下载的暗色笔画计数接近 0；
  - 同一帧的封面、标题、继续阅读、简介和目录已完整显示；
  - 后续帧胶囊变成带图标的玻璃外观，位置和槽位不变。
- 旧 contact sheet 标注的关键时间与逐帧顺序不完全对齐（VFR，容器平均 fps 不等于每帧时间戳）；本结论以顺序帧和实际像素为准。复现帧拼图在 `E:/dsh workspace/evidence/detail-glass/detail-blank-to-icons.png`，不进源码交付。

### 2. 源码路径（可直接解释空底座）

`lib/widgets/apple_glass_chrome.dart`：

- `_AppleChromeState._nativeReady` 初始为 `false`；`showingPreview = !_nativeReady || _deferPreviewHandoff`。
- `_NativeSurfaceGate` 在 `visible == false` 时不绘制 `UiKitView` 的 `PlatformViewLayer`，因此首帧只能看到 Flutter 占位。
- `_created`（platform view created 回调）才把 `_nativeReady` 置真；如果页面已经进入 entrance slide，`_deferPreviewHandoff` 还会把 handoff 推迟到 at rest。
- 修复前：
  - `AppleGlassActions` 的 `attachmentFallback` 是仅含 `_glassCapsulePreviewDecoration` 的 `DecoratedBox`，没有动作图标；
  - `AppleGlassButton` 的 `attachmentFallback` 是同样的玻璃装饰包 `Opacity(opacity: 0, child: fallback)`，图标被显式隐藏。
- 因此“空玻璃底座先出、图标后出”是占位内容缺失，不是原生视图随机空帧。

### 3. `NovelInfoCubit` / 可选历史

录屏中空底座出现时，详情正文和目录已经完整显示，说明 `NovelInfoLoaded` 已经发出；可选历史读取不是该次图标 handoff 的直接原因。

`NovelInfoCubit.load()` 仍会等待可选历史后才发第一个 `NovelInfoLoaded`，这会延后整页和动作条的出现；但一旦动作条出现，本轮占位已是完整控件，不会再现空底座。为避免无必要的状态/进度重排，本轮没有改 `novel_info_cubit.dart`。新增测试专门覆盖“缓存命中 detail + 晚到 history”路径。

## 修改

### `lib/widgets/apple_glass_chrome.dart`

- `AppleGlassActions`
  - 新增 `_buildActionPreview`：按当前 `actions` 生成 Row，每个 `Expanded` 槽宽等于 `buttonSize`（详情 44pt），`Icon` 使用 `iconSize`（22pt），与原生 `configureActionButtons` 的 22pt 图标/44pt 槽位一致。
  - 禁用 action 的占位图标使用 `foregroundColor` 38% alpha，与原生禁用态一致。
  - 预览不是 `IconButton`、不带 tap/semantics；外层仍由 `_AppleChrome` 的 `IgnorePointer + ExcludeFocus + ExcludeSemantics` 包裹，不会在挂载窗口期产生重复动作。
  - `attachmentFallback` 改为“玻璃装饰 + 完整动作预览”。
- `AppleGlassButton`
  - `attachmentFallback` 不再把 fallback 设为 opacity 0，而是玻璃装饰 + 真实 fallback（图标/选中色由调用方决定）。
  - 详情收藏圆钮的 selected/primary tint、white icon 因此在首帧就成立。
- 未改：
  - `_NativeSurfaceGate` 的可见性语义；
  - platform view 只创建一次、covered 只禁输入不换外观；
  - route warmup、`_deferPreviewHandoff`、`onPlatformViewCreated` 时序；
  - `AppleGlassIcon` 的 test5 字号/槽位/图标配置；
  - `animateChanges` / `_widthCeiling` 书架工具栏逻辑。

### 测试

- 新增 `test/detail_glass_handoff_test.dart`：
  1. 延迟 UIKit `create` 回复，断言 `AppleGlassActions` 和选中态 `AppleGlassButton` 的预览已含完整图标/22pt 尺寸/白色图标，随后 handoff 到两个原生 `UiKitView`，preview 消失。
  2. `NovelInfoPage` 使用快速 detail + 挂起 history 的模拟缓存路径：history 完成前不出现空玻璃；Loaded 后动作条 preview 立即完整，再 handoff 到原生视图。
- 更新 `test/ios_glass_navigation_test.dart` 的旧保护断言：
  - 原断言“挂载 preview 中不得有 `Icon`”改为“preview 里必须有 2 个 22pt 图标，且仍不得出现可交互 `IconButton`”。这不是删除防护，而是更新真实新行为。

## 验证结果

```text
flutter analyze --no-pub lib/widgets/apple_glass_chrome.dart test/detail_glass_handoff_test.dart test/ios_glass_navigation_test.dart
→ No issues found!

flutter test --no-pub test/detail_glass_handoff_test.dart
→ 2/2 passed

flutter test --no-pub test/detail_glass_handoff_test.dart test/ios_solid_surfaces_test.dart test/detail_loading_and_reveal_test.dart test/ios_shelf_toolbar_motion_test.dart
→ 32/32 passed（含 detail handoff 专项）

flutter test --no-pub test/ios_glass_navigation_test.dart
→ 34 passed, 1 known failure:
   reader controls reverse smoothly over the same paper
   Actual y=587.02，旧断言区间 544..575。
   这是既有 ReaderMenuMotion(mass=1, stiffness=144, damping=21.6) 与旧断言的差异，
   本轮未改阅读菜单参数，未为通过该测试回退。
```

未做全量测试；未进行 Xcode 编译或真机验收。Windows 无 UIKit，不能把 widget/channel 模拟当作设备玻璃渲染证明。

## 保留项

- 书架 test2 左上同款玻璃、右上 toolbar `animateChanges` / `_widthCeiling` / 单平台视图未改。
- 详情手风琴、真实变化的局部进度、阅读返回不整页重播未改。
- 原生连续 `UISlider`、正文翻页、来源/账号隔离未改。
- Android 行为未改；`apple_glass_chrome.dart` 只在 `usesAppleGlass` 分支和 `appleGlassPlatformViews` 真机路径生效。
- 未改 `AGENTS.md`、版本、CI、PR 或 index。

## 剩余原生/设备边界

1. 本轮没有新增 Swift “first layout / first draw” ready 回执。handoff 仍以 `onPlatformViewCreated` 为准；Flutter 占位现在内容完整，设备上不太应再看到空图标底座，但**原生玻璃材质首次合成是否还有一帧材质差异**，需要 iPhone 真机录屏或 Xcode 事件追踪确认。
2. 可选 history 仍会延后详情页的第一个 Loaded。录屏证据显示它不是本次空图标闪的直接原因；若产品还要求“动作条与封面同一帧出现”，应另做 Loaded 状态拆分，不能靠增加延时掩盖。
3. 相关视频为 VFR，contact sheet 时间标签与逐帧顺序存在偏差；本报告的空白帧结论以顺序帧 4018–4025 为准。

## DSH 实现交接回执

- 源工作区：`D:/Projects/LiteTale`，分支 `feat/expressive-sources`，HEAD `7f5cb216a6cb7dce43e4d1ab94787d5c83355321`。
- 本轮实际修改：
  - `lib/widgets/apple_glass_chrome.dart`
  - `test/ios_glass_navigation_test.dart`（更新占位断言）
  - `test/detail_glass_handoff_test.dart`（新增）
  - `docs/IOS_DETAIL_GLASS_HANDOFF_2026-12-02.md`（本文）
- 未改 `novel_info_page.dart` / `novel_info_cubit.dart` / `AppleGlassPlugin.swift`：根因在 Flutter 占位内容，native ready handshake 不是消除空图标底座的必要条件。
- 未 merge PR、未封装、未改版本、未 push；真实 index 未改；未覆盖 Codex/Neon 共享改动。

## Codex 实际验收

- 已读取 DSH 任务 `b06047f9-c8b8-4b3a-8924-f2f50381c7e4` 的完成回执，并逐项核对相对 test2 快照 `b7350a01f4728d96dab3d70be5ac94a6bf40fa94` 的源码差异。生产改动仅为 `apple_glass_chrome.dart` 的完整图标占位及一处格式整理；详情页/Cubit、Swift 插件、书架页面、AppMotion 均保持原内容。
- 独立执行 `detail_glass_handoff_test.dart`、`ios_shelf_toolbar_motion_test.dart`、`bookshelf_cover_flight_test.dart`：**9 项通过**。
- 独立执行导航套件中覆盖页面、双向转场、延迟原生回复、详情/书架控件复用、侧滑取消、图标槽位等相关用例：**8 项通过**。
- 合计 **17 项定向检查通过**，3 个相关文件静态分析无问题；差异空白检查通过。
- 日志：`build/qa/latest-pr-review-20261202/dsh-handoff-acceptance-tests.log`、`dsh-handoff-navigation-tests.log`、`dsh-handoff-acceptance-analyze.log`。
- 代码验收通过的范围是“首帧完整占位，消除确定性的空底座后补图标”，没有新增 Swift 首次绘制回执，不能据此保证原生材质合成完全无闪。没有新增实体或 Xcode 验收结论。
- 没有重跑已知不匹配的旧阅读菜单时序断言，也没有回退用户已选定的菜单参数。未封装，已交付 test2 IPA 不包含本轮修复；PR #7 仍未合并，主项目仍不存在其 `source_cache_store.dart`。
