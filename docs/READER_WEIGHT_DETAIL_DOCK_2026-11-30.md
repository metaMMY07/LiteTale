# 阅读字重与详情底栏收起（2026-11-30）

本轮在共享工作区 `D:/Projects/LiteTale` 直接修改，未 reset/checkout/commit/push，未打包或改版本。此前的 test3 交付包不被本轮改动覆盖。

## 一、详情页底栏

### iOS 策略

`IosDockController` 新增普通详情路由策略，默认路由名为 `/novel/info`：

- 推入详情时不立即隐藏底栏。详情路由的 `animation` 完成后，若路由已 onstage，再发布详情已入场状态；Hero 的隐藏测量帧不会被当作到达。
- `_DockReveal` 保留同一个 `AppleGlassBottomBar` 子树和原生平台视图。详情入场完成后，用既有 180ms `_BottomRevealClipper` 从底部裁剪，同时 `SlideTransition` 向下移动 18%，动画结束后才 `Offstage`；不会一 push 就 Offstage，也不会在封面 Hero 尚未完成时截断。
- 返回时反向走同一套 180ms 裁剪/位移恢复。恢复完成后原生底栏仍是同一个 element，tab selection 和 UIKit 玻璃实例不重建。
- 详情进入评论等子页时，详情路由仍在 Navigator 栈内，`detailHidden` 保持；子页 pop 回详情也不会闪出底栏。详情本身 pop 后，底栏才恢复。
- 边缘返回手势开始时先恢复底栏，使页面跟随手指可见；取消手势且详情重新 settled 后再收起。手势完成返回则直接恢复。
- `MediaQuery.disableAnimationsOf` 为真时，入场完成后直接切换隐藏状态，不播放额外 180ms 动画。
- 阅读全屏路由的既有行为不变：仍走 `fullscreenRoutes`，由阅读路由自己的动画/裁剪控制。

### Android 检查

Android 没有 `IosAppDockHost` 第二套悬浮底栏。首页 `Scaffold.bottomNavigationBar` 属于首页路由；`/novel/info` 是独立的正常 `HorizontalCoverPageRoute`，页面使用默认不透明 `Scaffold`（`AndroidDetailInsets` 只补充状态栏稳定性），详情稳态覆盖首页底栏，不会新增详情底栏。阅读页全屏策略没有改动。当前只在 Windows 上做源码/Widget 级核对，未做 Android 实体设备截图。

## 二、可持久化字重

### 偏好

新增 `lib/pages/novel/font_weight_cubit.dart`：

- 属性键 `font_weight`，默认 `400`，有效值 `100..900` 且必须为 100 的整数倍。
- 缺失或旧版本数据默认 400；格式错误、非整数、越界或非百位值回退 400，不覆盖旧键。
- 保存失败仍更新当前会话值，避免设置面板状态与阅读渲染不同步。
- `snapshotSettingKeys` 已包含 `font_weight`；数据恢复后 `reloadSnapshotSettings` 重新加载，启动时 `InitPage` 加载，主 `MaterialApp` 提供 `FontWeightCubit`。

### 实际阅读渲染

- `readerBodyStyle` 接受用户字重。`readerEffectiveWeight` 将用户字重与系统无障碍粗体叠加：系统粗体时 `(user + 300).clamp(400, 900)`，因此用户选 100 时仍至少 400，选 700 时仍为 900，不会降低可访问性；字体实际是否含该字重交给字体渲染系统。
- 分页/绘制共用 `readerBodyStyle`：`ReaderPaginator`、`ReaderPaginationCache`、`ReaderCubit` 的解析分页、`ReaderPage` 的正文、HTML 滚动阅读的 `ParsedStyledText`/普通文本、听书页文本均使用同一有效字重。
- `ReaderViewportLayout` 保存当前 `fontWeight`，分页状态随 `ReaderLoaded.layout` 一起发布；读中改变字重通过既有 `reloadCurrentPage`（分页/本地 EPUB）或 HTML 阅读的可见锚点恢复路径重排，阅读位置仍由 `ReaderPosition` / 可见 DOM offset 恢复。
- CSS/本地 EPUB：CSS 分页 options 增加 `fontWeight`，`epub_page_engine.js` 将有效字重写入正文 `font-weight`；CSS recipe/cache id 由完整 options 参与，旧分页/图片栅格缓存不会跨字重复用。`readerPaginationAlgorithmVersion` 从 2 升到 3，旧分页缓存自然失效。
- iOS Apple Books 是系统外部阅读器，应用无法把本字重注入其排版；本应用内 Flutter 阅读页、HTML 滚动页和 Android 本地 EPUB CSS 路径生效，外部 Apple Books 不受控制。这是真实边界，不把外部阅读器算作已适配。

### 设置面板

- `ReaderSettingsBinding` 的「排版」增加「字重」slider：100、200、…、900，默认 400，值标签不带单位；iOS 原生 SwiftUI Form 与 Flutter fallback 共用同一 configuration。
- iOS SwiftUI Form 使用通用 slider 行，步长 100，原生 `Slider` 的 accessibility adjustable 也按 100 增加/减少。
- Android/Flutter 面板新增 `ReaderSettingSlider`，显式 step 100、divisions 8，滑动值按 100 吸附；拖动期间只显示草稿值，松手才保存并触发重排。
- 所有相关 provider/route 已接上 `FontWeightCubit`；测试环境缺少该 provider 时使用 400 的安全 fallback，不改变生产路径。

## 三、修改文件

- 底栏：`lib/widgets/ios_app_dock.dart`
- 字重：`lib/pages/novel/font_weight_cubit.dart`、`lib/services/reader_typography.dart`、`lib/services/reader_paginator.dart`、`lib/services/reader_viewport_layout.dart`、`lib/services/reader_pagination_cache.dart`
- 阅读入口/正文：`lib/pages/novel/reader_cubit.dart`、`reader_page.dart`、`html_reader_page.dart`、`reader_listening_page.dart`、`reader_route.dart`
- 设置/持久化：`lib/widgets/reader_settings_binding.dart`、`reader_settings_panel.dart`、`lib/main.dart`、`lib/pages/init_page.dart`、`lib/settings/data_settings_page.dart`、`lib/settings/data_snapshot.dart`
- CSS：`lib/assets/epub_page_engine.js`
- 测试：`test/ios_glass_navigation_test.dart`、`test/reader_weight_test.dart`、`test/reader_pagination_cache_test.dart`、`test/reader_controls_test.dart`、`test/reader_panel_fix_test.dart`

未编辑 AGY 独占的 `recommend_page.dart`、`source_website.dart`、`book_details_view.dart` 书签颜色段、`AppleGlassPlugin.swift` 原生书签前景色；未改阅读正文翻页节奏。

## 四、实际检查

- `flutter analyze`：本轮相关 22 个生产/测试文件无问题。
- `test/ios_glass_navigation_test.dart`：36 项通过，包含：
  - 详情入场中底栏仍在；
  - 入场完成后收起；
  - 评论子页不闪底栏；
  - 返回恢复同一底栏 element；
  - 取消边缘手势先显示、settle 后再收起；
  - 减少动态效果直接隐藏。
- `test/reader_weight_test.dart`：2 项通过（属性持久化/恢复与坏值回退；系统粗体叠加）。
- `test/reader_pagination_cache_test.dart`：8 项通过，包含字重参与 exact key。
- `test/reader_controls_test.dart`：14 项通过，包含 Flutter 排版面板字重行。
- `test/reader_panel_fix_test.dart`：5 项通过，包含原生 configuration 的字重范围/步长/默认值。
- `test/reader_text_layout_test.dart`：5 项通过，默认 400 不改变既有样本分页。
- `test/settings_layout_test.dart`：5 项通过；直接构造 `ReaderSettingsPanel` 时使用 400 安全 fallback。
- `test/data_snapshot_test.dart`：8 项通过，设置快照仍可导出/恢复；字重键已加入白名单。
- `test/reader_speech_test.dart` 的听书相关 5 项通过；听书文本也读取有效字重。
- `node --check lib/assets/epub_page_engine.js`：语法检查通过。

没有跑全仓回归；没有 Android 实体、iPhone/iPad 实体或 Xcode 本轮编译。Flutter 测试不能证明 iOS SwiftUI 原生滑杆的实际手势、UIKit 玻璃实例、真机帧率或 Apple Books 外部阅读字重。

## 五、待真机/后续

1. iOS 真机确认：详情 push 后封面 Hero 完整飞行，底栏在约 400ms 页面入场后才开始 180ms 收起；返回和取消边缘手势的视觉顺序。
2. 详情进入评论、下载、来源切换等子页，再返回首页/书架时确认无底栏闪烁、无重建。
3. Android 真机确认详情稳态没有底栏或第二套悬浮底栏，并复测首页/阅读全屏转换。
4. 字重 100..900 在系统字体、导入字体、CJK 字体缺字重时的实际回退外观；系统无障碍粗体叠加；读中改字重后的分页/HTML/本地 EPUB 锚点。
5. iOS Apple Books 外部阅读器不受本应用字重控制；若要控制该系统阅读器，需要另立系统级方案。
