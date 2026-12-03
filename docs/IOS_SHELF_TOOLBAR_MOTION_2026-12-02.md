# 2026-12-02 iOS 书架右上工具栏展开/退场动效交接说明

## 目标与分工边界
- 本轮仅针对 **iOS**（不改版本、不封装、不触发 CI、不改 `AGENTS.md`、不改 `test/ios_solid_surfaces_test.dart`）。
- Antigravity Gemini Neon 负责书架右上玻璃工具栏从 2 图标（`88pt`）到 4 图标（`176pt`）的右锚点连续展开/收缩与内容模糊淡变交互；左侧「全部书源」选源组件、`AppleGlassMenu` / `AppleGlassToolbar` / `prepareSourceButton` 与 `AppleGlassSourceGeometry` 由 Codex 负责，彼此严格保留各自工作区改动。

## 参考媒体观察与适配策略
- 参考视频 `D:/Tencent Files/3062278642/nt_qq/nt_data/Video/2026-12/Ori/c88b8649ca4136c8d2f4dadf3afd75db.mp4` 及抽帧图 `build/qa/ios-shelf-toolbar-20261202/toolbar-reference-contact.png`、`toolbar-reference-crops.png`：
  - `0.88~0.99s` 起笔收缩淡出旧动作，同时玻璃胶囊右侧锚点保持固定；
  - `1.04~1.19s` 同一块液态玻璃连续向左拓宽，内容经柔和淡变/轻缩放显现，约 `1.30s` 落稳（完整展开约 `420ms`，整段退场/切换非整页推拉）；
  - 结合 `7a798d0e269e77feed6353f3bfe6165b.png`（双图标普通态）与 `8dd5e0ee0b378f2ab7359c8eec88e0ef.png`（四图标编辑态），将右端 `44pt` 高/胶囊圆角与 `test5` 22pt 符号图标外观扩展为 `2动作 88pt <-> 4动作 176pt`（保持原生与 fallback 视觉节奏一致，不改写为全屏搜索条）。

## 修改文件清单与实现参数

1. [lib/widgets/apple_glass_chrome.dart](../lib/widgets/apple_glass_chrome.dart)（仅 `AppleGlassActions` 区域与相关导入）
   - 默认保持 `animateChanges = false`（详情、阅读、历史与文件夹左上角返回按钮均不开启，避免全应用所有动作条误触发）。
   - 开启 `animateChanges: true` 时，`AppleGlassActions` 转由 `_AppleGlassActionsState` 持有单一底层 `_AppleChrome`（单一 `UiKitView` 实例贯穿整个书架生命周期，不重建/不替换两块玻璃）：
     - **宽度连续形变**：`_widthController`（`AnimationController.unbounded`）使用近临界阻尼弹簧 `SpringDescription(mass: 1, stiffness: 200, damping: 26)`、`Tolerance(distance: 0.1, velocity: 0.2)` 驱动外层 `SizedBox` 宽度（右对齐在 `AppBar.actions` 中连续向左侧展开/回缩）；以独立的 `_widthCeiling` 记录宽度弹簧上界，直到 `_runWidthSpring` 真正 settle 后才收紧，不随 `320ms` 图标淡出结束提前截断尾段宽度；快速反复点击「编辑书架 / 退出编辑」时保留当前物理速度直接反向接续，无起点跳变。
     - **图标模糊/缩放交叉淡变与安全隔离**：`_progressController`（复用 `AppMotion.enter = 420ms` / `AppMotion.exit = 320ms`）：
       - 仅当动作 ID 列表变化（如 `['new-folder','edit'] <-> ['interaction','move','delete','close']`）时触发动画；同一组动作内仅刷新 `enabled`（选中数量变化导致删除可点态变化）或 `select <-> reorder` 图标切换时保持静态原地更新，不重播容器动效。
       - Flutter fallback 在过渡态用 `ClipPath(StadiumBorder)` 裁剪，两个动作排均以 `PositionedDirectional(end: 0, width: slotWidth)` 按各自完整槽宽右锚定，避免 44pt 图标槽在半展开宽度时被挤压：
         - 旧动作组：`Interval(0.0, 0.38)` 淡出（`1 -> 0`）、缩放 `1.0 -> 0.86`、高斯模糊 `sigma 0 -> 2.6`，并在状态切换首帧即解除 `tooltip`、置 `onPressed: null`，套用 `IgnorePointer + ExcludeFocus + ExcludeSemantics`，杜绝过渡期内误触旧操作。
         - 新动作组：`Interval(0.18, 0.86, Curves.easeOutCubic)` 淡入、`0.88 -> 1.0` 缩放、`sigma 2.2 -> 0`，保持真实动作按钮（及各自的禁用态与快速关闭打断能力）。
     - **无障碍与平台防抖**：`MediaQuery.disableAnimationsOf(context)` 为真时直接跳转终态并省略 `'animateActions'`；`_AppleChrome` `onAction` 校验目标 `id` 是否仍在当前 `widget.actions` 内，拦截滞后异步回调。

2. [ios/Runner/AppleGlassPlugin.swift](../ios/Runner/AppleGlassPlugin.swift)（仅 `actions` 持久字段、`updateActions` / `configureActionButtons` / `layoutActionBars` 与 `layoutSubviews` 的 `surface` 分支）
   - 保持共享 `prepare`、`AppleGlassIcon`（`test5` 配置）、`toolbar` / `sourceButton` / `menuButton` 与 `surface` 实例复用，在检测到 `config["animateActions"] == true` 且 `actionIds` 变更（且 `window != nil && !UIAccessibility.isReduceMotionEnabled`）时：
     - 将原 `UIStackView` 转为 `outgoingActionBar`，首帧立刻置 `isUserInteractionEnabled = false`、`accessibilityElementsHidden = true` 及所有按钮 `isEnabled = false`，以 `bounds + center` 右锚定在 `outgoingActionWidth` 上，并用 `UIView.animate(0.16s, .curveEaseOut, .beginFromCurrentState)` 做 `alpha 1 -> 0`、`scale 0.86` 退场；
     - 新建交互式 `incoming` `UIStackView`（通过共用 `configureActionButtons` 配置 `22pt` 图标与高亮/禁用色），同样以 `bounds + center` 右锚定在 `actionBarTargetWidth` 完整宽度上，由 `surface.contentView.clipsToBounds = true` + 胶囊圆角 `min(bounds.width, bounds.height) / 2` 随 Flutter 宿主宽度的展开从右侧揭示，并用 `UIView.animate(0.28s, delay: 0.05s, .curveEaseOut, .allowUserInteraction, .beginFromCurrentState)` 从 `alpha = 0, scale = 0.88` 恢复到稳态。
     - 通过递增 `actionTransitionGeneration` 隔离连续快速反转的完成回调，防止先发后至的异步清理影响新状态。

3. [lib/pages/home/bookshelf_page.dart](../lib/pages/home/bookshelf_page.dart)
   - 仅在 `AppBar.actions` 的右上角主 `AppleGlassActions` 启用 `animateChanges: true`；文件夹内左上角静态单图标返回按钮与 Codex 负责的左侧 `sourceLeading` / `_ShelfSourcePicker` 均保持原样。

4. [test/ios_shelf_toolbar_motion_test.dart](../test/ios_shelf_toolbar_motion_test.dart)
   - 新增 3 组 iOS 定向 Widget 测试（覆盖 Flutter fallback 动效与 `UiKitView` MethodChannel 视图身份）。

## 定向分析与测试结果
- `flutter analyze --no-pub lib/widgets/apple_glass_chrome.dart lib/pages/home/bookshelf_page.dart test/ios_shelf_toolbar_motion_test.dart`：通过（0 issues）。
- `flutter test --no-pub test/ios_shelf_toolbar_motion_test.dart`：3 项全部通过（含 `88pt -> 176pt` 右锚点中间态宽高、旧动作屏蔽、`120ms` 中途快速反向无跳变、跨 `320ms` 收尾相邻帧连续性、选中/禁用态及排序图标切换不误重播、`disableAnimations` 直达、`appleGlassPlatformViews = true` 下仅创建 `1` 次原生视图并拦截过期 `edit` 回调，以及真实 `BookshelfPage` 编辑/多选/删除启用/拖动排序/快速退出流程）。
- `flutter test --no-pub test/ios_solid_surfaces_test.dart`：**14 项全部通过**（含 Codex 左侧选源集成 `bookshelf source filter matches the neutral Discover glass capsule and still filters sources`）。
- `flutter test --no-pub test/ios_shelf_menu_test.dart`：**2 项全部通过**。
- `flutter test --no-pub test/ios_glass_navigation_test.dart` 定向过滤（`AppleGlassActions`、`discovery toolbar`、`detail keeps the dock`）：**3 项全部通过**。

## 边界说明
- 本机环境为 Windows，无 Xcode 编译器与真机连接：以上测试通过 Flutter Widget fallback（`appleGlassPlatformViews = false`）与 mock `SystemChannels.platform_views` / `MethodChannel` 通道验证逻辑，Swift 代码仅完成源码与接口静态核对。**实际 Xcode 编译、iOS 26 真机上 `UIGlassEffect` 在逐帧变宽时的边缘形变平滑度、模糊退场观感与触控流畅度仍需 iOS CI / 真机实测验收。**
- 先前运行全量 `ios_glass_navigation_test.dart` 时已知旧阅读菜单测试 `reader controls reverse smoothly over the same paper`（`y = 587.02` vs 旧断言区间 `544..575`）因既定 `ReaderMenuMotion` 参数（`mass=1, stiffness=144, damping=21.6`）产生差异，与本轮书架右上工具栏改动无关，未调整阅读模块。
