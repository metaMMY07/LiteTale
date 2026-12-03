# Kira 卡片 / 设置行按住反馈（2026-12-02）

## 结论

本轮把书封卡片、书架 / 历史 / 本地卡、我的 / 设置分组行的按压反馈统一为“从真实触点铺开、按住保持、松开退去”的局部状态层。反馈层在控件自身圆角内裁剪，位于不透明封面上方、行文字下方；不再整卡缩放或抬起。长按业务仍由原 `InkWell` / `GestureDetector` 手势竞技场执行一次，设置行不新增长按菜单。

## 固定参考

### Kira v1.7.8 提交

- Release: <https://github.com/caolib/kira/releases/tag/v1.7.8>
- annotated tag object: `26503b0dda238fddba8ccb33dfbec806e61879a6`
- tag 指向的真实提交: `4f7d744349af13817c43fc9ecebe37b4a358af18`
- `pubspec.yaml`: `version: 1.7.8+676`

### Kira 共用按压实现

按 tag 解包源码（`kira-1.7.8/`）核对：

- `lib/pages/profile/profile_cards.dart`
  - `_buildDataSettingsCard` 直接使用 `ListTile(title:, trailing: chevron, onTap:)`；书签、浏览记录等行没有自定义按压容器、没有长按菜单。
- `lib/widgets/setting_tile_group.dart`
  - `_SettingTile.build` 为每个 `ListTile` 提供 `Material(color:, borderRadius:, clipBehavior: Clip.antiAlias, elevation:, surfaceTintColor: Colors.transparent, child:)`。
  - 这使 Material ink 的状态层被卡片圆角裁剪；源码没有自定义 `InkWell` 或按压层。
- `lib/main.dart`
  - `_buildTheme` 只设置 `useMaterial3: true`、配色、卡片与其他组件主题；没有覆写 `splashFactory`、`splashColor`、`highlightColor`。
  - 因此录屏中的层来自 Material 默认 ink（径向 splash + pressed highlight），不是业务页面手绘。

Flutter 3.29.3 的默认 `InkSplash` 为 1 s 未确认展开、200 ms 淡出；Kira 的 Flutter SDK 可能不同。下面的时长与颜色以录屏帧测量为准，源码只用于确认机制与路径。

### 用户录屏

- 原视频：`D:/Tencent Files/3062278642/nt_qq/nt_data/Video/2026-12/Ori/f289286bd9e963009886ba26d12880aa.mp4`
- 元数据：`build/qa/motion-dispatch-20261202/video-metadata.json`（307 帧 / 59.883 fps / 5.127 s / 1206x2622）
- Contact sheet：`build/qa/motion-dispatch-20261202/kira-long-press-contact.png`
- 本轮用 OpenCV 按时间点取全分辨率帧，重点观察 0.75–1.90 s 与 3.90–4.95 s：

1. **书签行（约 0.9–1.9 s）**
   - 0.75 s 尚未出现状态层；0.90 s 行内从右侧触点附近开始变灰，左侧仍有明显亮区。
   - 1.10 s 触点附近更深，1.75 s 整行达到稳定灰层并保持；触点系统光标始终停留在行右端，卡片/行没有位移或缩放。
   - 1.90 s 仍按住；书签页是在松开后通过普通点击导航进入的，不是长按菜单。
2. **浏览记录行（约 4.0–4.9 s）**
   - 4.02 s 行左侧仍亮、右侧已出现状态层；4.10–4.55 s 铺满并保持；4.70 s 列表有轻微位移但状态层仍随按住保留；4.95 s 松开后恢复原色。
3. **像素测量（浅色背景）**
   - 书签行基准亮度约 `242`；0.90 s 左侧约 `236`、触点附近约 `223`；1.10 s 触点附近约 `203`；1.75 s 整行约 `203`。
   - 浏览记录行 4.02 s 左侧约 `216`、触点附近约 `203`；4.55 s 整行约 `203`。
   - 这些数值说明不是整行同时淡入的纯矩形层，而是从触点向外的圆形边界，同时叠加了 Material 的 pressed highlight。

## 实现

### 新共用层

`lib/widgets/press_feedback.dart`

- `PressFeedbackMotion`
  - `expand = 620 ms`
  - `fade = 180 ms`
  - `dragSlop = 18 logical px`
  - `Curves.easeOutCubic`
  - 局部常量，未改 `AppMotion.spring` / `readerMenuSpring`。
- `PressFeedbackLayer`
  - 接收 `active`、真实触点 `origin`、每次按压递增的 `epoch`、颜色、`borderRadius` / `ShapeBorder`、`underlay`。
  - `_RadialPressPainter` 以触点为圆心，按到四角的最大距离扩散；`ClipRRect` 或 `ShapeBorderClipper` 裁剪到控件形状。
  - 松开时只反向淡出 `Opacity`，不缩小半径；新的按压会从新触点、进度 0 重新开始。
  - 减少动态效果时直接显示 settled 层，松开直接清除，不做扩散/淡出动画。
- `PressableSurface`
  - 保留 `InkWell` 负责 tap / long press 竞技场、语义、键盘激活；关闭其 `splash` / `highlight`，由 `PressFeedbackLayer` 提供可见层。
  - `Listener` 记录 pointer down 的 `localPosition`；移动超过 18 px 或移出控件即关闭当前视觉层，不触发点击。
  - 长按回调只调用一次；长按赢得竞技场后通过 `_longPressHeld` 让状态层保持到 pointer up。
  - `ModalRoute` 的 `animation` / `secondaryAnimation` 以及 `TickerMode` 失活时清除按压；`mounted` 检查覆盖路由退出时仍在路上的 pointer up。
  - `passive` 模式供已有 `InkWell` 的容器只添加视觉层。

### 卡片入口

- `lib/widgets/book_card_ink.dart`
  - 改为 `StatelessWidget`，Android / iOS 都走 `PressableSurface`；其他平台保留原 `InkWell` 回退。
  - 移除 `Transform.scale` 和 `AppSpringBuilder` 的整卡缩放；`onTap` / `onLongPress` 直接交给 `InkWell`。
  - 因为封面不透明，状态层默认在 child 之上；仍在卡片 `borderRadius` 内裁剪。
- 汇入该入口的现有组件无需逐页改：
  - `lib/widgets/apple_book_cover.dart`
  - `lib/widgets/novel_card.dart`
  - `lib/widgets/novel_cover_card.dart`
  - `lib/widgets/bookshelf_tile.dart`
  - `lib/pages/home/bookshelf_classic_page.dart` 的 `_ShelfNovelCard`
  - 历史 / 本地卡：`IosSolidCard(pressFeedback: true)` 在 iOS 走 `IosPressFeedback`；Android 仍由既有内层 Material `InkWell` 提供原生径向 splash。
- `lib/widgets/bookshelf_tile.dart`
  - 新增可选 `onLongPress` 并传入 `BookCardInk`，`Semantics.button` 同时识别 tap / long press。
- `lib/pages/home/bookshelf_page.dart`
  - `_IosShelfBookTile` 新增 `onLongPress` 字段；书格调用点把已有的“进入多选”回调传下来。此前 iOS 书架网格没有把该回调接到 `BookshelfTile`，这次补齐；Android `_ShelfNovelCard` 原路径不变。

### 设置行入口

- `lib/widgets/ios_solid_surface.dart` 的 `IosPressFeedback`
  - 用 `PressFeedbackLayer` 替换旧的整块 `AnimatedContainer` 立方淡入。
  - pointer down 记录 `origin`、递增 `_pressEpoch`；移动超 18 px 或越界取消。
  - `onLongPress` 不再先清状态；`onTapCancel` 只在 pointer 已结束时清理，避免长按赢得竞技场时提前熄灭。
  - `underlay` 保持行文字、图标、chevron 在状态层之上。
- `lib/settings/settings_widgets.dart`
  - `IosSettingsRow`：`IosPressFeedback(underlay: true, borderRadius: zero)`，浅色 `black 12%` / 深色 `white 14%`；无长按业务也保持按压。
  - `MaterialSettingsRow`：用 `PressableSurface(underlay: true, borderRadius: zero)` 替换裸 `InkWell`，Android / iOS 都走同一个局部层；不增加长按菜单。
  - `SettingsEntry`（对应旧称 SettingsTile）：保留 `ListTile` 的原生 Material ink，叠加一层很轻的被动 `IosPressFeedback`（浅色 6% / 深色 8%），避免双层状态层过暗；没有新增业务菜单。
- 未改 `book_details_view.dart`、`novel_info_page.dart`、`detail_text_motion.dart` 及其详情测试；未改 `AGENTS.md`、版本号、CI 或发布配置。

## 覆盖入口清单

| 入口 | 文件 | 行为 |
| --- | --- | --- |
| 书封 / 书架 / 搜索 / 推荐卡 | `BookCardInk` → `PressableSurface` | tap、长按多选、滚动取消、径向状态层、无缩放 |
| iOS 书封 | `AppleBookCover` → `BookCardInk` | 同上；Hero 仍由原 `Hero` 子树承担 |
| Android 书封 | `NovelCard` / `NovelCoverCard` → `BookCardInk` | 同上；封面缓存子树的 key / 结构未改 |
| iOS 书架格 | `BookshelfTile` ← `_IosShelfBookTile` | 新增长按回调向下传递；点击仍打开 / 选择 |
| 历史卡 | `IosSolidCard(pressFeedback: true)` + 内层 `InkWell` | iOS 走 `IosPressFeedback`；Android 原生 Material ink |
| 本地书卡 | 同上 | iOS 走 `IosPressFeedback`；Android 原生 Material ink |
| iOS 设置行 | `IosSettingsRow` | 按住高亮、无长按菜单、松开恢复 |
| Android 设置行 | `MaterialSettingsRow` | 同上，跨平台共用 `PressableSurface` |
| 设置 ListTile | `SettingsEntry` | 保留原生行按压，不增加业务菜单 |

## 实际检查

命令均在本机 `D:/Projects/LiteTale`、`PUB_CACHE=D:/CodexToolchains/pub-cache`、Flutter 3.29.3 下执行：

```text
flutter analyze --no-pub lib/widgets/press_feedback.dart lib/widgets/book_card_ink.dart lib/widgets/ios_solid_surface.dart lib/settings/settings_widgets.dart lib/widgets/bookshelf_tile.dart lib/pages/home/bookshelf_page.dart test/press_feedback_test.dart test/app_motion_test.dart test/ios_solid_surfaces_test.dart
→ No issues found!

flutter test --no-pub test/press_feedback_test.dart test/app_motion_test.dart test/ios_solid_surfaces_test.dart test/settings_layout_test.dart test/bookshelf_cover_flight_test.dart test/ios_shelf_menu_test.dart test/local_epub_library_management_test.dart --reporter compact
→ 53/53 passed
```

专项测试：

- `test/press_feedback_test.dart`（7 个）
  - 径向层从右侧触点扩散、左侧先亮后暗、圆角外保持未着色、松开淡出。
  - 减少动态效果时立即显示 settled 层并立即清除。
  - 长按只触发一次、不误触 tap；快速连续 tap 仍分别触发。
  - iOS 设置行 / Android 设置行按住 600 ms 保持高亮、无长按菜单、松开后只 tap 一次。
  - `BookshelfTile` 长按只回调一次、不打开书籍，松开后仍是可点击卡。
  - 路由覆盖时清除按压层。
- `test/app_motion_test.dart`
  - 原“按压缩到 0.985”断言改为“卡片宽度不变 + `PressFeedbackLayer.active` 为真”；长按仍为 1 次、tap 为 0。
- `test/ios_solid_surfaces_test.dart`
  - 我的页“书源与账号”行：按住 80 ms 出现状态层、alpha < 0.15、文字/图标/chevron 仍在；拖出取消；push/pop 后不粘住；reduceMotion 下立即出现/清除。
  - `IosPressFeedback` 单卡测试同步改为检查径向层 active，而不是旧 `AnimatedContainer`。

实现截图（仅本轮本机检查，不随源码交付）：`E:/dsh workspace/evidence/impl-row-press.png`、`impl-card-press.png`。截图确认行层在分组圆角内、书封层在封面与标题之上，且整卡外框未移动。

`settings_layout_test.dart` 运行中仍会打印一条既有的“月”按钮 hit-test 警告（测试最终通过），本轮未改该统计页布局，未把警告当作新增回归。

## 限制

- 未启动 iOS 模拟器或 Android 真机，未做真机触感/性能验收；上述结论是 widget 测试、像素采样和帧分析，不是真机证明。
- 未封装、未改版本号、未触发 CI、未 push。
- Android 历史 / 本地卡的外层仍是既有 `IosSolidCard` 容器，内层 Material `InkWell` 保留平台默认 splash 时长；本轮显式零动画适配覆盖新的 `PressFeedbackLayer`、`BookCardInk` 和设置行。若后续要求 Android 历史 / 本地卡也完全走自定义零动画层，需要再改这两个页面的容器接线。
- Neon 正在使用的 `lib/widgets/detail_progress_motion.dart` 未改；它通过 `IosPressFeedback(passive: true)` 消费本次升级后的局部径向层，公开参数保持不变。若该文件的最终调用点改成主动手势，请 Neon 再确认一次 `passive` / `onTap` 的归属。
- Kira 的 Flutter 版本与本地 3.29.3 不完全相同；未把 Flutter 默认 1 s `InkSplash` 当作 Kira 运行时硬参数，时长以录屏为准。
- `SettingsEntry` 仍同时有 `ListTile` 原生 ink 和很轻的被动层；这是为了不破坏既有 ListTile 语义 / 平台观感，视觉上不是单层。

## Codex 复核回执

- 基线：`D:/Projects/LiteTale`，`feat/expressive-sources`，HEAD `7f5cb216a6cb7dce43e4d1ab94787d5c83355321`。
- 未 checkout / reset / stash，未改真实 index，未覆盖其他未跟踪修改。
- 本轮新增 / 修改：
  - `lib/widgets/press_feedback.dart`（新）
  - `lib/widgets/book_card_ink.dart`
  - `lib/widgets/ios_solid_surface.dart`（仅 `IosPressFeedback` 按压层区域）
  - `lib/settings/settings_widgets.dart`（三处设置行按压接线）
  - `lib/widgets/bookshelf_tile.dart`（可选 `onLongPress`）
  - `lib/pages/home/bookshelf_page.dart`（iOS 书架格长按回调透传）
  - `test/press_feedback_test.dart`（新）
  - `test/app_motion_test.dart`
  - `test/ios_solid_surfaces_test.dart`
  - `docs/KIRA_CARD_PRESS_MOTION_2026-12-02.md`（本文）
- Neon 独占文件未触碰；`AGENTS.md` 未改。
