# Novella 1.9.0 动效参考（只读审查）

## 范围与结论

审查对象是 `C:\Users\30622\Downloads\Novella-1.9.0.zip`，条目均直接通过 `zipfile` 读取，未解压、未执行、未构建。ZIP 内工程是 Flutter 工程，不是 Compose 工程：Android 应用插件使用 Flutter Gradle 插件（`Novella-1.9.0/android/app/build.gradle.kts:1-4`），Android host 只有 `MainActivity`；未发现 Compose 依赖或 Compose 动画调用。`MainActivity` 只做 edge-to-edge、系统栏和 Flutter `MethodChannel`（`Novella-1.9.0/android/app/src/main/kotlin/sh/celia/novella/MainActivity.kt:11-56`）。Manifest 的 `enableOnBackInvokedCallback="true"`（`Novella-1.9.0/android/app/src/main/AndroidManifest.xml:5-14`）也没有配套的自定义返回动画。

因此下面把 Dart 中**确实被调用的**动画和平台分支列为参考；`MaterialPageRoute`、`PopupMenuButton`、`showModalBottomSheet`、`NavigationBar` 等没有在应用代码中指定时长/曲线的地方，明确记为“SDK/组件默认”，不从当前 Flutter SDK 猜一个数值。

## 导航、返回与 Hero

| 场景 | 实际实现与证据 | 时长/曲线与平台差异 |
|---|---|---|
| 详情/顶层页面 push | `AppRouteLauncher.pushDetail`、`pushReplacementDetail`、`pushTopLevel` 都直接创建 `MaterialPageRoute`：`Novella-1.9.0/lib/core/navigation/app_route_launcher.dart:116-199`。大屏只改变使用哪个 pane 的 `Navigator`，仍然 push 同一个 route（`.../app_route_launcher.dart:133-143,165-176`）。 | 应用没有 `PageRouteBuilder`、`PageTransitionsTheme` 或 transition duration；动画由当前 Flutter/Material route 默认决定，不能从此 ZIP 得出固定毫秒值。`lib/main.dart:541-621` 的 `MaterialApp` 也没有设置 `pageTransitionsTheme`。 |
| Android/紧凑主导航 | `MainPage` 用 `AdaptiveScaffold` + `AdaptiveBottomNavigationBar`，内容是 `IndexedStack`（`Novella-1.9.0/lib/features/main_page.dart:236-245`）；点击只在 `_handleTabChanged` 中 `setState` 改 index（`.../main_page.dart:154-180`）。 | 没有页面 slide/fade；Android 的 `AdaptiveScaffold` 分支构造标准 `NavigationBar`（`Novella-1.9.0/packages/adaptive_platform_ui/lib/src/widgets/adaptive_scaffold.dart:567-682`），未设置 app 自定义时长/曲线。 |
| 桌面/大屏主导航 | `NavigationRail` 与内容 `IndexedStack` 并排（`Novella-1.9.0/lib/features/main_page.dart:318-399`）。二级 pane 也是 `IndexedStack`，其内部才有独立 `Navigator`（`.../main_page.dart:400-435`）。 | tab 切换本身没有页面转场；桌面与 Android 的主内容都保持在栈内。 |
| 书籍封面 Hero | 搜索/首页/书架等列表把封面放入 `Hero`，详情页用相同 tag（例如首页继续阅读：`Novella-1.9.0/lib/features/home/home_page.dart:773-822`；详情目标：`Novella-1.9.0/lib/features/book/book_detail_page.dart:1610-1645`）。书架排序时通过 `HeroMode(enabled: !showSortHandle)` 关闭 Hero（`Novella-1.9.0/lib/features/shelf/shelf_page.dart:545-570`）。 | 只有首页“继续阅读”显式提供 `flightShuttleBuilder`：push 时固定使用来源 child，返回时使用目标 child（`.../home_page.dart:793-812`）；没有自定义 Hero duration/curve/rect tween，飞行时长随 route/SDK 默认。用户当前明确不接受封面放大效果，因此这部分是“识别到的原实现”，不是 LiteTale 应照搬的方案。 |
| 阅读器背景页 route | 分页阅读器在 iOS 使用 `CupertinoPageRoute`，否则 `MaterialPageRoute`（`Novella-1.9.0/lib/features/reader/reader_paged_page.dart:2984-3013`）；滚动阅读器同样在 `.../reader_scroll_page.dart:1742-1774` 分支。 | Android、Windows、macOS 都走 Material route；只有 iOS/特定 iOS26 样式在 push 前暂时隐藏原生 overlay 120ms（分页 `.../reader_paged_page.dart:2987-2995`，滚动 `.../reader_scroll_page.dart:1745-1754`）。这 120ms 是 overlay 协调，不是 route duration。 |

## 菜单、底部 sheet 与列表控件

| 场景 | 实际实现与证据 | 时长/曲线与平台差异 |
|---|---|---|
| 阅读器顶部菜单 | 分页阅读器在 iOS/macOS 调用 `AdaptivePopupMenuButton`，其他平台直接用 Material `PopupMenuButton`（`Novella-1.9.0/lib/features/reader/reader_paged_page.dart:3059-3129`）。滚动阅读器使用同一类平台分支，菜单项处理位于 `.../reader_scroll_page.dart:3040-3133`。 | Android 分支最终使用 `PopupMenuButton`（`Novella-1.9.0/packages/adaptive_platform_ui/lib/src/widgets/adaptive_popup_menu_button.dart:42-50,133-141,250-340`），应用没有给 popup 指定 duration/curve；macOS 在阅读器调用方落入 iOS/macOS 自适应菜单，其他桌面调用方是否使用该组件不能泛化。 |
| 长按 context menu | `AdaptiveContextMenu` 的 Android 分支是长按后定位 `showMenu`，不是自绘动画（`Novella-1.9.0/packages/adaptive_platform_ui/lib/src/widgets/adaptive_context_menu.dart:68-152`）。 | Android 的 popup 动效由 Material `showMenu` 默认提供，代码没有自定义时长；iOS 走 `CupertinoContextMenu`，不能作为 Android 参考。 |
| 章节列表 | `showReaderChapterListSheet` 调用 `showModalBottomSheet`，启用 safe area、drag handle、scroll controlled，并把内容放进 `DraggableScrollableSheet(initial=.6,min=.3,max=.6)`（`Novella-1.9.0/lib/features/reader/shared/reader_chapter_sheet.dart:47-62`）；列表是普通 `ListView.builder`，点击先 pop 再回调（`.../reader_chapter_sheet.dart:87-150`）。 | sheet 的出现/消失没有传 `sheetAnimationStyle` 或 controller，时长/曲线是 Flutter bottom sheet 默认；拖拽范围是明确的 30%–60%，不是自定义进出动画。 |
| 阅读信息/title sheet | `showReaderTitleSheet` 也是 `showModalBottomSheet`，参数只有 `isScrollControlled/useSafeArea/showDragHandle`（`Novella-1.9.0/lib/features/reader/shared/reader_title_sheet.dart:23-37`）。页码 Slider 是直接拖动、在 `onChangeEnd` 回调 `onPageSelected`（`.../reader_title_sheet.dart:305-334`），没有额外补间。 | 没有应用定义的 sheet duration/curve；页码跳转是否动画由分页阅读器的 `readerPagedNoAnimation` 决定，见下文。 |
| Android 自适应 ExpansionTile | 包自身显式动画控制器只在 iOS 自定义分支使用：icon 旋转 0→0.25，300ms，`easeInOutCubic`（`Novella-1.9.0/packages/adaptive_platform_ui/lib/src/widgets/adaptive_expansion_tile.dart:128-168`）；iOS 背景 250ms、内容尺寸 300ms（`.../adaptive_expansion_tile.dart:202-204,361-377`）。Android 直接返回标准 `ExpansionTile`（`.../adaptive_expansion_tile.dart:386-410`）。 | Android 没有该包自定义的固定 duration/curve，应保留 Material `ExpansionTile` 的 SDK 行为。 |
| Android tab/list 页面 | `AdaptiveTabBarView` 的 Android 分支是 `TabBar` + `TabBarView`（`Novella-1.9.0/packages/adaptive_platform_ui/lib/src/widgets/adaptive_tab_view.dart:144-171`），未配置动画参数；仅 iOS 的 segmented control 点击才显式 `PageController.animateToPage(300ms,easeInOut)`（`.../adaptive_tab_view.dart:102-109,114-139`）。 | 300ms 只属于 iOS segmented control；不能把它当 Android tab 动效。 |

## 阅读器的显式动画

### 分页阅读器

| 动作 | 真实代码 | 时长/曲线/触发条件 |
|---|---|---|
| 点按左右区翻页、title sheet 选页 | `_goToPage` 调用 `PageController.animateToPage`（`Novella-1.9.0/lib/features/reader/reader_paged_page.dart:2483-2498`）；左右 35%/65% 区域触发点在 `.../reader_paged_page.dart:3539-3563`。 | `220ms` + `Curves.easeOutCubic`。设置 `readerPagedNoAnimation` 时禁用 PageView physics，并改用手势累计阈值后 `jumpToPage`（`.../reader_paged_page.dart:3441-3449,3598-3618`；手势收尾 `2528-2554`）。 |
| 阅读主题/封面取色 | 整个阅读器包 `AnimatedTheme`（`.../reader_paged_page.dart:3316-3321`）。 | `400ms` + `Curves.easeOutCubic`；用于当前 ColorScheme 变化，不是翻页转场。 |
| 脚注 popover | `_FootnoteAnchor` 用 Overlay + `FadeTransition`，`AnimationController` 正向 160ms、反向 120ms，正向 `easeOutCubic`、反向 `easeInCubic`（`.../reader_paged_page.dart:3788-3804,3864-3907`）。 | 点击脚注 marker 打开；点空白/切页关闭。动画只有 opacity，没有 scale/slide。 |
| 长标题跑马灯 | `_TitleMarqueeText` 测量超宽标题后，以两份文本循环平移；起始/每轮结束停顿 2s，速度 30px/s，持续时间按 `(textWidth + 48) / 30` 动态计算（`.../reader_paged_page.dart:4161-4260`）。 | 非固定 duration，也没有显式 Curves；`AnimationController` 线性推进 `Transform.translate`。 |

### 滚动阅读器

| 动作 | 真实代码 | 时长/曲线/触发条件 |
|---|---|---|
| 顶部/底部工具栏显隐 | 一个 `_barsAnimController` 初始化为 visible=1（`Novella-1.9.0/lib/features/reader/reader_scroll_page.dart:1547-1555`），点击正文 `_toggleBars` 正向/反向（`.../reader_scroll_page.dart:1731-1739`）。顶部使用 y=`-1.0→0`，底部使用 x=`1.5→0` 的 `FractionalTranslation`（`.../reader_scroll_page.dart:2825-2845,3149-3170`）。 | `250ms`，两个方向都使用 `Curves.easeOutCubic`；代码明确是纯滑动，未叠加 opacity。滚动到顶/底边缘时若栏已隐藏会自动展开（`.../reader_scroll_page.dart:1466-1488`）。 |
| 阅读主题 | 最外层 `AnimatedTheme`（`Novella-1.9.0/lib/features/reader/reader_scroll_page.dart:2119-2123`）。 | `400ms` + `Curves.easeOutCubic`，与分页阅读器一致。 |
| 脚注 popover / 长标题 | 滚动阅读器复制了分页阅读器的脚注 fade（`.../reader_scroll_page.dart:3539-3555,3629-3638`）和动态速度跑马灯（`.../reader_scroll_page.dart:3890-3991,4030-4037`）。 | 脚注 160/120ms，`easeOutCubic/easeInCubic`；跑马灯 2s 停顿、30px/s、持续时间按文本宽度计算。 |

## 封面、图片和一般列表过渡

这些是 ZIP 中实际存在的实现，但与当前产品取舍有关：用户已明确要求移除封面放大与图片淡入，不能因为它们存在于参考工程就照搬。

| 场景 | 真实实现与证据 | 参数/取舍 |
|---|---|---|
| 封面图片加载 | `BookCoverImage` 在 placeholder 常驻的 Stack 上让网络图 `AnimatedOpacity` 淡入（`Novella-1.9.0/lib/src/widgets/book_cover_image.dart:9-12,27-41,257-268`）。 | 默认 `fadeInDuration=200ms`，`Curves.easeOut`。这是列表/详情封面加载动画，用户已要求完全移除该类图片淡入。 |
| 长按封面预览 | `BookCoverPreviewer` 建 Overlay，背景 blur 和图片同时 `FadeTransition` + `ScaleTransition`（`Novella-1.9.0/lib/src/widgets/book_cover_previewer.dart:25-39,51-111`），长按开始打开、结束/取消反向移除（`.../book_cover_previewer.dart:113-141`）。 | `200ms`，`Curves.easeInOut`；这是封面放大预览，用户已要求移除，不作为 LiteTale 目标行为。 |
| 网格标题变化 | `BookGridTitle(animated: true)` 用 `AnimatedSwitcher`，透明度加 y=`0.08→0` 的 slide（`Novella-1.9.0/lib/src/widgets/book_grid_title.dart:29-68`）。 | `180ms`，进入 `easeOutCubic`、退出 `easeInCubic`；只有调用方传 `animated: true` 才生效。 |
| 封面角标显隐 | `_AnimatedBookCornerBadge` 同时做 opacity 和 scale 0.92→1（`Novella-1.9.0/lib/src/widgets/book_type_badge.dart:288-310`）；`BookTypeBadge` 默认 duration 在 `.../book_type_badge.dart:318-334`。 | 默认 `180ms` + `easeOutCubic`。这是角标状态变化，不是页面/封面 Hero。 |
| 社区回复高亮与定位 | 回复卡 `AnimatedContainer` 在高亮状态变化时变色/边框，`180ms` + `easeOut`（`Novella-1.9.0/lib/features/community/community_thread_page.dart:1181-1198,1366-1381`）；跳转回复使用 `Scrollable.ensureVisible`（`.../community_thread_page.dart:341-352`）。 | 高亮 180ms；定位滚动 280ms + `easeOutCubic`。 |
| 阅读器图片预览 | `showReaderImagePreview` 使用 `showGeneralDialog`，黑色 barrier，内容 Fade + Scale 0.98→1（`Novella-1.9.0/lib/features/reader/shared/reader_image_view.dart:46-79`）；PhotoView 自身带 `PhotoViewHeroAttributes`（`.../reader_image_view.dart:101-129`）。 | dialog transition `180ms`，进入 `easeOutCubic`、返回 `easeInCubic`。这属于图片查看器，不是书籍封面 Hero；当前用户同样不接受图片淡入/放大效果时应删除该组合，而不是改用另一种默认猜测。 |

## 可直接交给重做实现的边界

1. 可证实的阅读器数字是：分页翻页 `220ms/easeOutCubic`；滚动阅读器工具栏单 controller `250ms/easeOutCubic`，顶部 y=`-1→0`、底部 x=`1.5→0`，纯滑动；脚注 `160ms/120ms`；阅读主题 `400ms/easeOutCubic`。
2. 路由、Android popup、bottom sheet、Android `NavigationBar`、Android `TabBarView` 在 Novella 代码中没有自定义固定时长；不要把 Flutter SDK 默认值写成产品常量，也不要从 Android host 的 `enableOnBackInvokedCallback` 推导自定义 predictive-back/FadeForwards 实现。
3. Hero、封面图片淡入、封面长按放大、图片预览 Fade+Scale 都是 ZIP 中真实存在的实现，但当前用户明确要求移除封面放大与图片淡入；这份参考保留它们作为“已识别且拒绝照搬”的证据。
4. Android 与桌面差异应按调用方判断：Android 主导航是 `NavigationBar` + `IndexedStack`；大屏桌面是 `NavigationRail` + `IndexedStack`；Reader 背景页 Android/桌面走 `MaterialPageRoute`，iOS 才走 `CupertinoPageRoute`。不要把 iOS 分支的 sheet/tab 动画数值移植到 Android。

