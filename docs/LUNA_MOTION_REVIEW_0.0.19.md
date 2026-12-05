# Luna 动画代码审查 · 0.0.19-dev.1

审查对象：`feat/android-motion`，工作区基线 `5ecf52c`，Flutter `3.29.3`（`D:\CodexToolchains\flutter-3.29.3\flutter`）。本次仅做只读代码审查，未修改源代码、未构建、未操作设备，也未把此前独立 ADB 事件注入时截图未移动列为缺陷。连续边缘手势已由交接方验证能看到当前页缩小、右移、淡出并露出上一页。

## 已确认问题

### P1 · 异步重新分页会覆盖期间产生的最新页码，且挂载中的 PageView 没有同步路径

证据：

- `lib/pages/novel/reader_cubit.dart:141-144` 在 `reloadCurrentPage()` 开始时只读取一次 `currentPageIndex`。
- `lib/pages/novel/reader_cubit.dart:151` 随后等待 `chapterContent()`；该方法没有先发出 `ReaderLoading`（`145` 行仍是注释），因此原来的 `_ReaderView` 和 `PageController` 会继续挂载。
- `lib/pages/novel/reader_page.dart:132-141` 中 `_pageController` 只在 `initState()` 创建，没有 `didUpdateWidget()` 或其他重排同步。
- 等待期间，`lib/pages/novel/reader_page.dart:366-371` 的 `onPageChanged` 仍可把 Cubit 状态推进到新页（硬件音量键也继续由 `:277-304` 处理）。
- 请求完成后，`reloadCurrentPage()` 在 `lib/pages/novel/reader_cubit.dart:172-181` 用最初捕获的页码发出新的 `ReaderLoaded`，没有重新读取最新状态、没有校正挂载中的 controller，也没有为被截断的页码写回阅读历史。

可复现序列：阅读器位于第 1 页，设置面板触发任一 `reloadCurrentPage()`（例如 `lib/pages/novel/reader_page.dart:1014-1017`）；请求尚未返回时关闭面板或按音量键翻到第 2 页；返回结果仍会把 Cubit 状态写回第 1 页，而 PageView controller 仍在第 2 页。若新字号/边距减少了页数，`:168-170` 还会把状态页码截断，但同样没有把 controller 设到该截断页。结果是页面显示、状态和后续历史保存可能互相落后，退出后再次打开也可能从错误位置开始。

最小修正建议：在 `reloadCurrentPage()` 提交结果前重新读取同一章节的最新 `ReaderLoaded.currentPageIndex` 并按新页数 clamp；随后由 `_ReaderViewState.didUpdateWidget()`（或带 key 重建 controller）执行一次 `jumpToPage()`，并在发生 clamp 时同步 `progressPage`。如果重载期间不允许翻页，也必须在同一处显式阻止音量/翻页事件直到提交完成。

### P2 · 自定义 Android builder 意外使用了 300 ms 路由时长，未使用 Fade Forwards 的 800 ms 时序

证据：

- `lib/theme/app_motion.dart:17-18` 的 `AndroidPageTransitionsBuilder` 没有覆写 `transitionDuration` 或 `reverseTransitionDuration`。
- Flutter 3.29.3 的 `PageTransitionsBuilder` 默认 `transitionDuration` 是 300 ms，`reverseTransitionDuration` 默认跟随它（`packages/flutter/lib/src/material/page_transitions_theme.dart:623-631`）。`MaterialRouteTransitionMixin` 用所选 builder 的这两个 getter 创建/更新 route controller（`packages/flutter/lib/src/material/page.dart:88-101`）。
- 被组合进来的 Flutter `FadeForwardsPageTransitionsBuilder` 明确声明 `transitionDuration` 为 800 ms（`packages/flutter/lib/src/material/page_transitions_theme.dart:744-758`），但该 getter 不会因为内部调用 `buildTransitions()` 而传递给外层自定义 builder。

因此当前普通 push/pop 仍然会执行 Fade Forwards 的横向淡入淡出，但所有区间（包括其 0–75% 淡入和 0–25% 淡出）被 route controller 压缩到 300 ms；这与“组合 Flutter 3.29.3 Fade Forwards”所代表的 SDK 时序不一致。现有测试只检查 60 ms 中间帧和最终 settle，没有断言总时长。

最小修正建议：在 `AndroidPageTransitionsBuilder` 明确覆写正向和反向时长，取 `FadeForwardsPageTransitionsBuilder` 的 800 ms，或明确把 300 ms 记录为产品选择并相应调整交接文档与测试预期，避免依赖基类默认值。

## 未发现可证实阻断

- `lib/theme/app_motion.dart:32-45` 在普通导航时把外层 PredictiveBack 的 primary/secondary 固定为完成/静止帧，把原始 route animation 留给内层 Fade Forwards；手势期间则反向把原始 animation 交给外层。对照 Flutter 3.29.3 的 PredictiveBack fallback（`predictive_back_page_transitions_builder.dart:51-69`），未发现这些常量导致手势失效的证据。
- Flutter 3.29.3 的 `SnapshotController` 默认 `allowSnapshotting=false`（`widgets/snapshot_widget.dart:50-54`）；本组合的外层 Zoom fallback 收到的是停止的常量动画，未发现其把内层 Fade Forwards 冻结成快照的可证实路径。
- `lib/widgets/novel_cover_card.dart:16-18,33-37` 为每个卡片实例创建独立 tag，并把同一 tag 传到详情；`lib/widgets/book_cover_hero.dart:12-16` 在非减少动画模式下启用 `transitionOnUserGestures`。详情加载中、失败和成功路径均保留目标 Hero（`lib/pages/novel/novel_info_page.dart:170-193,372-380,414-423`），未发现重复 tag 或预测返回 Hero 缺失问题。
- `ReaderPageController` 的 `_turning` 与 `position.isScrollingNotifier`（`lib/services/reader_page_controller.dart:8-27`）能阻止普通点击/音量翻页重入；本次发现的重入缺口在异步重分页/章节状态提交，而不是 220 ms `animateToPage` 本身。

## 2026-09-12 有界复查

原 P1 已解决：

- `lib/pages/novel/reader_cubit.dart:145-155` 在内容请求完成后重新读取同一章节的最新 `ReaderLoaded.currentPageIndex`，并在章节已切换或请求已过期时返回。
- `lib/pages/novel/reader_page.dart:112-119` 使用 `ObjectKey(state.pages)` 在重新分页后重建 `_ReaderView`，使 `ReaderPageController` 以最新 clamp 后的页码重新挂载。
- `lib/pages/novel/reader_cubit.dart:171-186` 对缩页结果 clamp 并保存页历史；`integration_test/android_motion_test.dart:197-222` 覆盖延迟请求期间翻页、controller 页码、缩页到单页和持久化 `progressPage`。

原 P2 已关闭：`lib/theme/app_motion.dart:20-25` 已显式声明正反向 300 ms，并注释这是频繁浏览场景的产品选择；因此它不再是未使用 Flutter Fade Forwards 800 ms 的缺陷。

本次复查未发现新的交付阻断。保留一个边界观察：`ObjectKey(state.pages)` 会在新页表提交时 dispose 旧 controller。如果重新分页恰好在 220 ms `animateToPage` 尚未触发 `onPageChanged` 的短窗口完成，进行中的一次翻页可能被取消；当前新增回归在释放 gate 前先 `pumpAndSettle()` 完成翻页（`:197-209`），没有覆盖这个精确时序。它是低概率的交互边界，不改变本次 P1 已解决、无新阻断的结论。
