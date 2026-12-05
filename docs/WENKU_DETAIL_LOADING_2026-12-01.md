# iOS 系统菊花加载指示全覆盖与双端详情文字加载显现记录（2026-12-01）

> **最新需求覆盖（2026-12-01 / v1.2.8 内部 159）**：用户随后明确要求从阅读侧滑/退出返回详情时不再重播已加载文字、封面或按钮动画，因此已移除本文后述 `_returnRevealEpoch` / `returnRevealEpoch` 返回重播路径；仅真实 `loading -> loaded` 的首次加载方向显现、封面 Hero、`loadHistory` 进度同步与来源会话隔离保持有效。详见 [V1_2_8_DELIVERY_2026-12-01.md](file:///D:/Projects/LiteTale/docs/V1_2_8_DELIVERY_2026-12-01.md) 与 `AGENTS.md`。

## 1. 任务范围与协作边界

本次工作在共享工作区 `D:/Projects/LiteTale` 上完成（不改版本、不封装、不提交推送），涵盖两项独立能力以及读者退出返回详情的文字重播追加需求：

1. **iOS 加载指示全覆盖（系统 `CupertinoActivityIndicator`）**
2. **双端详情文字加载与返回显现（参照参考项目 `D:/Projects/LiteTale/build/qa/wenku-motion-20261201/reference` 提交 `ebcd7f1891b54a92fc045c372974d70ec829f10a` 与录屏序列图 `03dc92afb635e163a2f8f11c35a99b68-contact.png`）**

### 文件所有权与并行同步说明

- **未触碰 Codex 独占文件**：`reader_controls.dart`、`reader_settings_panel.dart`、`reader_draggable_sheet.dart`、`ios_solid_surface.dart`、`material_control_motion.dart`、`wavy_slider_track_shape.dart`、`reader_page.dart`、`html_reader_page.dart`、`app_motion.dart`、`damped_slider.dart`、`reader_content_reveal.dart`。
- **关于 `lib/widgets/app_launch_screen.dart`**：在较早阶段移除了 `AppLoadingIndicator(size: 24)` 上仅对 iOS 生效的蓝色 `color` 覆盖（[app_launch_screen.dart](file:///D:/Projects/LiteTale/lib/widgets/app_launch_screen.dart#L41-L44)），使启动加载指示器遵循系统默认中性色；在收到 Codex 接手 `app_launch_screen.dart` 启动图标淡出的同步通知后，未再修改该文件。
- **`lib/widgets/ios_solid_surface.dart` 按钮内 spinner**：扫描中发现该文件存在一处直接 `CircularProgressIndicator`，已按协作约定同步给 Codex，由 Codex 在其独占范围内替换为 `AppLoadingIndicator`。

---

## 2. iOS 加载指示器改动清单

### 2.1 共用入口 [app_loading_indicator.dart](file:///D:/Projects/LiteTale/lib/widgets/app_loading_indicator.dart)

- iOS（`defaultTargetPlatform == TargetPlatform.iOS`）分支不再绘制旋转 `CircularProgressIndicator`，改为系统 `CupertinoActivityIndicator`：
  - 尺寸：`extent = size ?? 24.0`，半径 `radius: extent / 2`（支持外部显式 `size` 映射，例如 16/18/20/24）；
  - 颜色：保持传入 `color` 默认为 `null`（使用 `CupertinoActivityIndicator` 系统明暗中性辐条色 `_kActiveTickColor`，不读取主题主色/紫色）；实心主色按钮内部通过显式传入 `IconTheme.of(context).color` 保持前景色对比；
  - 减少动态效果与语义：读取 `MediaQuery.maybeOf(context)?.disableAnimations ?? false` 传入 `animating: !reduceMotion`，保留外层 `Semantics(label: '正在加载')` 与 `RepaintBoundary`。
- 非 iOS 平台（Android / 桌面）继续使用既有 `ExpressiveLoadingIndicator(size: size ?? 48, color: color)`。

### 2.2 全库扫描替换与下拉刷新适配

将非 Codex 独占文件中的直接 `CircularProgressIndicator` 全部收敛为 `AppLoadingIndicator`，并将非自适应 `RefreshIndicator(` 统一改为 `RefreshIndicator.adaptive(`（iOS 渲染系统 `CupertinoActivityIndicator`，Android 维持 Material `RefreshProgressIndicator`）：

- 页面与控件 `CircularProgressIndicator` -> `AppLoadingIndicator`：
  - [articlelist_page.dart](file:///D:/Projects/LiteTale/lib/pages/articlelist/articlelist_page.dart)
  - [about_page.dart](file:///D:/Projects/LiteTale/lib/pages/home/about_page.dart)（`usesMaterialYou` / 默认按钮内 `size: 18` + `IconTheme.of(context).color`）
  - [bookshelf_classic_page.dart](file:///D:/Projects/LiteTale/lib/pages/home/bookshelf_classic_page.dart)、[bookshelf_page.dart](file:///D:/Projects/LiteTale/lib/pages/home/bookshelf_page.dart)
  - [category_page.dart](file:///D:/Projects/LiteTale/lib/pages/home/category_page.dart)（分类栏 `size: 16`、续页 `size: 24`）
  - [font_settings_page.dart](file:///D:/Projects/LiteTale/lib/pages/home/font_settings_page.dart)（导入按钮内 `size: 18` + `IconTheme.of(context).color`）
  - [index_page.dart](file:///D:/Projects/LiteTale/lib/pages/home/index_page.dart)
  - [recommend_page.dart](file:///D:/Projects/LiteTale/lib/pages/home/recommend_page.dart)
  - [init_page.dart](file:///D:/Projects/LiteTale/lib/pages/init_page.dart)（`size: 24`）
  - [login_page.dart](file:///D:/Projects/LiteTale/lib/pages/login_page.dart)（验证码占位 `size: 24`、登录按钮内 `size: 20` + `IconTheme.of(context).color`）
  - [cf_action_loader.dart](file:///D:/Projects/LiteTale/lib/widgets/cf_action_loader.dart)
  - [reader_listening_voice_panel.dart](file:///D:/Projects/LiteTale/lib/widgets/reader_listening_voice_panel.dart)（双端收敛为 `AppLoadingIndicator(size: 20)`）
  - [reader_marks_panel.dart](file:///D:/Projects/LiteTale/lib/widgets/reader_marks_panel.dart)
  - [wenku8_verification_page.dart](file:///D:/Projects/LiteTale/lib/widgets/wenku8_verification_page.dart)（确认按钮内 `size: 18` + `IconTheme.of(context).color`）
- `RefreshIndicator(` -> `RefreshIndicator.adaptive(`：
  - `articlelist_page.dart`、`bookshelf_classic_page.dart`、`bookshelf_page.dart`、`category_page.dart`、`history_page.dart`、`index_page.dart`、`home/recommend_page.dart`、`recommend/recommend_page.dart`、`shelf_catalog_page.dart`。

未触动既有确定进度线性条与百分比展示。SwiftUI 侧未检索到需要更改的 `ProgressView`。

---

## 3. 双端详情文字加载显现与退出重播

### 3.1 参数来源

对照只读参考源码 `D:/Projects/LiteTale/build/qa/wenku-motion-20261201/reference`（commit `ebcd7f1891b54a92fc045c372974d70ec829f10a`）与 Codex 同步的 REA 事实基线：

- `reference/lib/motion_ui.dart`：`NovelMotion.reveal` / `NovelMotion.enter = 420ms`、`NovelMotion.ease = Curves.easeOutCubic`。
- `reference/lib/pages.dart`（L4358–L5005）：采用单页面共享 `AnimationController` 驱动多分段定向裁切与轻移显现（标题变更 `[0.00, 0.46]`、作者 `[0.09, 0.56]`、元信息 `[0.18, 0.64]`、操作/简介 `[0.22, 0.68]` / `[0.27, 0.76]`、目录标题 `[0.43, 0.88]`、前 8 条目录项 `0.48 + i*0.025 .. 0.78 + i*0.025`，离线/大于 8 条不启动动画）。

### 3.2 本项目实现（独立组件，不复制 GPL 源码引擎）

- 新增 [detail_text_motion.dart](file:///D:/Projects/LiteTale/lib/widgets/detail_text_motion.dart)：定义 `DetailTextMotion` 与 `DetailTextReveal`（`ClipRect` + `_DirectionalRevealClipper` + `Transform.translate` + 可选 `Opacity`）。当 `animation.value >= 1.0` 或 `MediaQuery.disableAnimationsOf(context)` 时直接返回 `child`，不残留包装层与 Ticker。
- [book_details_view.dart](file:///D:/Projects/LiteTale/lib/widgets/book_details_view.dart)：
  - `_BookDetailsViewState` 持有单一 `AnimationController _revealController`（`duration: 420ms`）。仅当首帧已有完整数据时保持 `value = 1.0`，避免把预加载/直接构造成页当成首次显现；当 `info` 从 `null` 转为真实详情（或 `sourceRevision` 重加载再次经历 `loading -> loaded`）时，若所属路由动画尚未完成则等待 `ModalRoute.of(context)?.animation` 到达 `completed` 后单次前向播放。
  - 书封面 Hero（`BookCoverImage` / `flight?.wrap`）、高斯背景与 `ReaderRoundAction`（iOS 原生 `AppleGlassButton`）均不被 `Opacity` 包裹或重播，保留既有 Hero 飞行与玻璃层合成。
  - 更新书架状态（`inShelf`）、外部摘要展开、分卷展开或目录滚动均不会重播文字动画。
  - 仅前 `DetailTextMotion.maxStaggeredRows`（`8`）条目录行使用 `DetailTextReveal`，80+ 卷长目录的离屏行与后续展卷零动画、零额外状态。
- [novel_info_page.dart](file:///D:/Projects/LiteTale/lib/pages/novel/novel_info_page.dart)：
  - `_NovelInfoContent` 改写为 `StatefulWidget` 维护 `_returnRevealEpoch`，并通过 `BookDetailsView.returnRevealEpoch` 触发返回重播。
  - `_navigateToReader` 在进入阅读器前捕获 `route = ModalRoute.of(context)`、`scope = bookNavigationScope(novelId)` 与当前 `NovelInfoLoaded` 快照；`await pushNovelReader`（内部通过 `pushAndWaitForPageExit` 等待 `page.completed`）仅当阅读路由真实退出完成时才返回，**iOS 侧滑中途取消停留在阅读页不会提前重播**。
  - 退出完成并校验 `mounted && route?.isCurrent != false && scope == bookNavigationScope(novelId)` 后，按原逻辑读取本地历史 `cubit.loadHistory()`（不重发详情网络请求），若当前仍处于同一本已加载书（`identical(after.novelInfo, currentState.novelInfo)`），递增 `_returnRevealEpoch` 重播一次文字显现；若期间源修订变更或详情页已迅速退场则直接放弃重播。

---

## 4. 静态分析与实测结果（最终编辑后执行）

工具链：`D:/CodexToolchains/flutter-3.29.3/flutter/bin/flutter.bat`（`PUB_CACHE=D:/CodexToolchains/pub-cache`）。

1. **全量 `lib/` 残留扫描**：
   - 经 Codex 完成 `ios_solid_surface.dart` 接入后，全量 `lib/` 内 `CircularProgressIndicator`、`RefreshProgressIndicator` 与非自适应 `RefreshIndicator(` 均已清零（0 命中）。
2. **静态分析**：
   - `flutter analyze --no-pub` 覆盖全部 23 个改/增源码与测试文件：`Analyzing 23 items... No issues found! (ran in 4.6s)`。
3. **新增与回归测试**：
   - `flutter test --no-pub test/expressive_loading_indicator_test.dart test/detail_loading_and_reveal_test.dart test/book_cover_details_test.dart test/reader_panel_fix_test.dart test/source_website_widgets_test.dart test/category_stability_test.dart test/ios_predictive_motion_test.dart`
   - 结果：**`+61: All tests passed!`**
   - 覆盖内容：iOS `AppLoadingIndicator` 与 `AppLaunchScreen` 默认中性 `CupertinoActivityIndicator`、`disableAnimations` 静止、显式尺寸/按钮白字、`CfActionLoader`、`BookDetailsView` 首次真实到达分段定向显现与 Hero 保持、路由推进完成后才启动显现、书签更新不重播、8 项封顶不波及离屏行、`NovelInfoPage` 阅读退场未完成不重播、退出完成后重载本地进度（零详情重请求）并重播显现、来源修订变更时忽略过期返回。
   - `flutter test --no-pub --plain-name "BookDetailsView" test/ios_solid_surfaces_test.dart`
   - 结果：**`+3: All tests passed!`**（验证双端 `BookDetailsView` 实心按钮/书签前景与 80 卷惰性列表未退化）。

---

## 5. 验证边界与限制

- 当前环境为 Windows，未在 iPhone / iPad 或 Android 实体机上安装运行，亦未重新执行 macOS Xcode 编译打包（无版本修改、无封装输出）。
- `CupertinoActivityIndicator` 真实高刷观感、Pull-to-Refresh 系统拉动弹性，以及阅读器退出瞬间到详情文字重播的真实视觉衔接节奏，需以真机验收为准。
