# 2026-12-02 详情页分卷手风琴与局部进度过渡记录

## 目标与范围
在共享工作区 `D:/Projects/LiteTale`（分支 `feat/expressive-sources`）为详情页 `BookDetailsView`（Android 与 iOS 双端生效）补齐两项局部细腻动效，保持封面 `Hero`、可取消右滑返回、初次到达显现与 `CustomScrollView` 懒加载锚点稳态，不做版本修改、封装打包、CI 触发或推送。

### 1. 分卷手风琴展开/收起动效
- 新增 [lib/widgets/detail_progress_motion.dart](../lib/widgets/detail_progress_motion.dart) 中的 `DetailProgressMotion`（`accordionDuration = 260ms`、`accordionCurve = Curves.easeInOutCubic`）与 `DetailCatalogAccordionBody`。
- 在 [lib/widgets/book_details_view.dart](../lib/widgets/book_details_view.dart) 中将目录 `SliverList` 的分卷展开/收起升级为可中断、可反向接续的状态驱动通道（`_AccordionChannel`）：
  - 单卷点击通过 `_toggleVolume` 为对应分卷建立独立 `_AccordionChannel`，展开与收起途中再次点击可直接从当前帧平滑反转，不回弹闪烁。
  - 点击「展开全部 / 收起全部」（`_toggleAllVolumes`）为发生状态变化的离线/可见分卷共用单个 `_bulkAccordionChannel`，避免批量创建几十个 Ticker；若中途点击其中某一卷，会从当前进度平滑提升到该卷的独立通道接管。
  - 分卷尾端折叠箭头改用 `RotationTransition` 与同一 `_AccordionChannel` 的 `curved` 曲线绑定 `0.0 <-> 0.5` turns，保证高度展开/收起与箭头旋转帧级同步。
  - 动画窗口策略（`maxAnimatedChaptersPerVolume = 18`）仅在 `0 < t < 1` 期间于单个 `SliverList` 槽位内以 `ClipRect + Align(alignment: Alignment.topCenter, heightFactor: t) + Opacity` 渲染至多前 18 章（覆盖首屏可见高度），既保持 `80+` 卷列表在「展开全部」时尾卷（如 `volume-79`）仍不预构建，也让 `1000+` 章长卷展开过程保持平滑且只读取少量首屏章节；动画结束后无缝交还给逐章懒加载的 `SliverList` 条目，并通过 `findChildIndexCallback`（`volume-row-*` / `volume-accordion-*` / `_ChapterRowKey`）保持可见表项 `Element` 与 `State` 连续。
  - 收起开始即传入 `interactive: false`，立即撤掉章节 `InkWell` 的 `ValueKey('chapter-$volumeIndex-${chapter.cid}')` 并包一层 `IgnorePointer + ExcludeFocus + ExcludeSemantics`，保证逻辑/键断言即时完成收起而视觉仍平滑收拢。
  - 当 `MediaQuery.disableAnimationsOf(context)` 为真时，单卷与全卷切换均跳过动画窗口直接跳转到位。

### 2. 阅读进度返回/推进的局部过渡
- 基于 `NovelInfoPage` / `NovelInfoCubit` 既有的真实退场完成后重拉 `loadHistory`、来源代数隔离与可取消侧滑防护（未恢复整页 `returnRevealEpoch` 重播），仅让真实发生进度变化的局部元素过渡（`progressDuration = 260ms`、`progressCurve = Curves.easeOutCubic`）：
  - **顶部主按钮文案（`DetailCtaLabelTransition`）**：仅当 `暂无可读章节` / `开始阅读` / `继续阅读` 标签真实变化时交叉淡入淡出。
  - **顶部按钮下方灰色当前章副标题（`DetailResumeChapterLabel`）**：仅当 `(chapterId, title)` 真实变化时交叉淡入淡出并做轻微位移（如 `"插图"` -> `"序幕"` 或 `null -> title`）。
  - **底部目录高亮行（`DetailCatalogChapterRow`）**：初始化直接落在当前稳态（滚动新进入视口的章节行不误播过渡）；仅在已挂载行的 `current` 布尔状态翻转时，旧高亮行与新高亮行各自平滑插值背景色（`primaryContainer <-> Colors.transparent`）、文字色（`onPrimaryContainer <-> onSurface`）及右侧图标缩放交叉淡变（`Icons.bookmark_rounded <-> Icons.chevron_right_rounded`，固定 `18x18` 占位）。
- 普通重构、`inShelf` 收藏态切换、未变化 `resumeChapterId`、未完成的 iOS 侧滑取消或 `sourceRevision` 变化后的过期回调均不会误触发上述过渡；`Text` 字号字重、行内边距与图标占位尺寸全程一致，长标题折行与滚动偏移保持稳定。`MediaQuery.disableAnimationsOf(context)` 下直达终态。

## 文件改动清单
- 新增：`lib/widgets/detail_progress_motion.dart`
- 修改：`lib/widgets/book_details_view.dart`
- 修改：`test/detail_loading_and_reveal_test.dart`
- 新增：`docs/DETAIL_ACCORDION_PROGRESS_MOTION_2026-12-02.md`
- 补充：`AGENTS.md`（仅顶部追加本轮条目，未改其他人记录）

## 验证范围与边界
- 使用工具链：`D:/CodexToolchains/flutter-3.29.3/flutter/bin/flutter.bat`，`PUB_CACHE=D:/CodexToolchains/pub-cache`。
- **已运行且全部通过的目标检查**：
  - `flutter analyze --no-pub lib/widgets/detail_progress_motion.dart lib/widgets/book_details_view.dart test/detail_loading_and_reveal_test.dart`：0 issues。
  - `flutter test --no-pub test/detail_loading_and_reveal_test.dart test/book_cover_details_test.dart`：覆盖单卷展开/收起与中途反向接续（iOS + Android）、80 卷 + 1000 章长卷「展开全部/收起全部」懒加载与 `disableAnimations`、真实阅读退场后顶部 CTA / `DetailResumeChapterLabel` 与底部 `DetailCatalogChapterRow`（出/入双行）局部过渡、标题/封面静止及行高稳定性测试全部通过。
  - `flutter test --no-pub test/ios_solid_surfaces_test.dart --name "BookDetailsView|detail title|Android keeps Material"`：过滤运行 `BookDetailsView` 相关用例。
- **未覆盖与共享工作区边界**：
  - 本次 `test/ios_solid_surfaces_test.dart` 中由 DSH 负责的其他控件用例（早期整文件运行时见 `test5图02` 与 `IosPressFeedback` 两处失败）不属于本轮详情页改动范围，本轮未修改 DSH 所属任何文件（`book_card_ink.dart`、`ios_solid_surface.dart`、`settings_widgets.dart`、`novel_card.dart`、`novel_cover_card.dart`、`apple_book_cover.dart` 及其测试）。
  - Windows 环境未执行整库全量回归测试，也未做真机实体帧率/手势实测与封装打包，实体表现交用户实机验收。
