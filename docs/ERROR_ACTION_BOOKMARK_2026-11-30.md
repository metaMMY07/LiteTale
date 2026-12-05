# 错误页操作收敛与详情页书签前景修复记录（2026-11-30）

## 1. 背景与目标

本次调整覆盖共享工作区 `D:/Projects/LiteTale` 内两项 UI 修复：

1. **详情页已收藏书签圆形按钮前景异常偏青**：
   - iOS `test3` 实机截图中，选中态 `detail-bookmark` 在蓝色 `.prominentGlass()` 圆形背景上的 `bookmark.fill` 前景混色偏青；同时需要保证 iOS 与 Android 在已加入书架时均呈现高对比白色前景，而未选中态透明中性玻璃按钮（`tint == nil`）继续保持自适应 `.label` / `onSurface` 颜色。
2. **加载失败 / 错误页按钮精简与单行化**：
   - 移除发现页与一般加载失败页多余的“选择其他书源”、“重试首页”以及额外“打开文库8验证 / 登录”按钮（保留账号设置/登录页中的真实校验入口，保留 `BiliRecoveryButton` 哔哩/幻梦恢复入口及既有网络/登录/限流语义）。
   - 将多行堆叠大胶囊收敛为：网站 URL 单独占一行，下方单行内居中放置 `打开原网站` 实心胶囊（最小高度 `48`）+ `48x48` 圆形实心刷新图标按钮（`SourceReloadIconButton`，Tooltip 与 Semantics 标签均为 `'重新加载'`）。

---

## 2. 根因分析与代码改动

### 2.1 详情页已收藏书签白色前景

- **根因**：
  - 在 `ios/Runner/AppleGlassPlugin.swift` 中，iOS 26 上使用 `UIButton.Configuration.prominentGlass()` 时，先前的逻辑为带 tint 的图标保留 `.alwaysTemplate` 图像渲染模式并将 `button.tintColor = tint`（主题蓝色），导致系统玻璃高亮与符号模板着色叠加，使预期白色的 `bookmark.fill` 偏青。
  - 在 `lib/widgets/book_details_view.dart` 中，Android 已加入书架分支原先与未加入状态共用 `AppButton.tonal`，未统一切换到以主题 `colors.primary` 为底的实心白前景样式。
- **改动**：
  - [ios/Runner/AppleGlassPlugin.swift](file:///D:/Projects/LiteTale/ios/Runner/AppleGlassPlugin.swift#L444-L515)：新增 `resolvedImageColoring(_:tint:foreground:)`，仅当 `tint != nil` 时将 `style.image` 设为带 `effectiveForeground` 的 `.alwaysOriginal`、`button.tintColor = effectiveForeground`（不再设为 `tint`），并通过 `configurationUpdateHandler` 在状态变化时维持 `baseForegroundColor` 与 `.alwaysOriginal` 图像；当 `tint == nil`（普通透明中性玻璃图标）时保持 `tintColor = nil`、`configurationUpdateHandler = nil` 与 `.alwaysTemplate`，避免影响其余透明玻璃按钮。
  - [lib/widgets/book_details_view.dart](file:///D:/Projects/LiteTale/lib/widgets/book_details_view.dart#L387-L438)：iOS `ReaderRoundAction(key: ValueKey('detail-bookmark'))` 在 `widget.inShelf` 时显式传入 `color: Colors.white`（未加入时 `colors.onSurface`）；Android 分支在 `widget.inShelf` 时使用 `AppButton.filled`（`backgroundColor: colors.primary`、`foregroundColor: Colors.white`、`iconColor: Colors.white`、`minimumSize: Size(56, 56)`）搭配 `IconTheme.merge(data: IconThemeData(color: Colors.white))`，未加入时保留 `AppButton.tonal`。

### 2.2 加载失败 / 错误页收敛

- **共用组件** [lib/widgets/source_website.dart](file:///D:/Projects/LiteTale/lib/widgets/source_website.dart#L1-L245)：
  - 为 `SourceWebsiteLink` 扩展可选参数 `inlineAction`、`filledAction = false`、`actionMinHeight`、`actionSpacing = 12`，使 URL 独立显示在上方一行，动作区通过居中 `Wrap`（`spacing` 与 `runSpacing` 适配窄屏/大字号换行）并排展示“打开原网站”与刷新按钮。
  - 新增 `SourceReloadIconButton`（`48x48` 圆形实心 `colors.primary` 背景 + `colors.onPrimary` `Icons.refresh_rounded`，带 `'重新加载'` `Tooltip` 与 `Semantics`）与 `SourceErrorActions`（对 `SourceId.localEpub` 仅展示刷新按钮，其余书源展示 `SourceWebsiteLink` + `SourceReloadIconButton`）。
- **接入页面**：
  - [lib/pages/home/recommend_page.dart](file:///D:/Projects/LiteTale/lib/pages/home/recommend_page.dart)：`RecommendError` 改用 `SourceErrorActions` + `BiliRecoveryButton`（仅 `bili`/`huanmeng`），移除 `'选择其他书源'`、`'重试首页'`、`'打开文库8验证 / 登录'` 与 `_openWenku8Site`；`RecommendPage` 增加 `@visibleForTesting createCubit` 以便注入测试。
  - [lib/pages/home/index_page.dart](file:///D:/Projects/LiteTale/lib/pages/home/index_page.dart)：`_Wenku8CatalogError` 改用居中的 `SourceErrorActions(source: SourceId.wenku8, onReload: onRetry, showAddress: !inline)`，移除 `Wenku8RecoveryButton` 与堆叠按钮。
  - [lib/pages/home/category_page.dart](file:///D:/Projects/LiteTale/lib/pages/home/category_page.dart)：从分类错误横幅、全屏错误及空态错误区移除 `Wenku8RecoveryButton`，统一接入 `SourceErrorActions`（标签栏内保留“重试加载分类”）。
  - [lib/pages/search_page.dart](file:///D:/Projects/LiteTale/lib/pages/search_page.dart)：全屏搜索错误页接入 `SourceErrorActions` + `BiliRecoveryButton`，移除搜索错误与加载更多错误中的 `Wenku8RecoveryButton`。
  - [lib/pages/novel/novel_info_page.dart](file:///D:/Projects/LiteTale/lib/pages/novel/novel_info_page.dart#L143-L195)：一般 `NovelInfoError` 改用 `SourceErrorActions` + `BiliRecoveryButton`，移除 `Wenku8RecoveryButton`；需要登录轻书架（`state.loginRequired`）分支保留原 `ShelfLoginPage` 入口。

### 2.3 未修改文件边界

- 未改动 `reviews_page.dart`、`reader_page.dart`、`html_reader_page.dart`、`reader_controls.dart`、`ios_app_dock.dart`、`main.dart`，也未改动任何已打包交付目录。

---

## 3. 静态分析与测试结果（最终编辑后实测）

工具链：`D:/CodexToolchains/flutter-3.29.3/flutter/bin/flutter.bat`（`PUB_CACHE=D:/CodexToolchains/pub-cache`）。

1. **静态分析**：
   - 命令：`flutter analyze --no-pub lib/widgets/book_details_view.dart lib/widgets/source_website.dart lib/pages/home/recommend_page.dart lib/pages/home/index_page.dart lib/pages/home/category_page.dart lib/pages/search_page.dart lib/pages/novel/novel_info_page.dart test/category_stability_test.dart test/ios_solid_surfaces_test.dart test/source_website_widgets_test.dart`
   - 结果：`Analyzing 10 items... No issues found! (ran in 4.7s)`
2. **错误页与详情页相关 6 个测试文件全量运行**：
   - 命令：`flutter test --no-pub test/source_website_widgets_test.dart test/category_stability_test.dart test/bili_recovery_button_test.dart test/wenku8_recovery_button_test.dart test/book_cover_details_test.dart test/reader_panel_fix_test.dart`
   - 结果：`+64: All tests passed!`（其中单独运行 `test/source_website_widgets_test.dart` 为 `+20: All tests passed!`，涵盖 `RecommendPage`、`SearchPage`、Bili 挑战页、`Huanmeng` 403 窄屏大字号不溢出与 `localEpub` 分支）。
3. **详情页书签前景定向测试**：
   - 命令：`flutter test --no-pub --plain-name "BookDetailsView" test/ios_solid_surfaces_test.dart`
   - 结果：`+3: All tests passed!`（覆盖 iOS 浅色/深色 `BookDetailsView` 与 Android `BookDetailsView` 已收藏白色前景）。
   - 说明：`test/ios_solid_surfaces_test.dart` 中其余阅读器设置字号/字体测试受并行协作修改影响未纳入本筛选，未改动该部分测试。
4. **顶部胶囊图标尺寸定向测试**：
   - 命令：`flutter test --no-pub --plain-name "detail and reader controls keep compact glyphs" test/ios_glass_navigation_test.dart`
   - 结果：`+1: All tests passed!`

---

## 4. 平台验证边界

- 当前环境为 Windows，无法运行 Xcode / Swift 编译与 iOS 26 真机 UI 渲染验证。
- `ios/Runner/AppleGlassPlugin.swift` 中 `.prominentGlass()` / `resolvedImageColoring(_:tint:foreground:)` / `configurationUpdateHandler` 的原生行为已完成代码核对与 Flutter 侧配合验证，仍需在 macOS / Xcode CI 或 iOS 真机上进一步编译与目视确认。
