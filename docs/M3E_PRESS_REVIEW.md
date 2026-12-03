# Novel card press feedback review

日期：2026-09-21

分支：`feat/venera-cover-fade`（0.0.19-dev.5）

范围：小说卡片的按压反馈；不涉及封面加载、Hero、页面转场或阅读器。

## 参考依据

已读取 `lnkiai/m3e-canvas` 的 `main` 分支，审查时的提交为
`d4330fadd749c9cc30dec413b7cf88858dad20b5`。

- `components/M3Node.tsx:128-160` 定义按压光效的 420 ms 扩散、从触点开始、裁剪在形状内，并在 reduced-motion 时将转场时长置零。
- `components/M3Node.tsx:182-214` 在 pointer down 建立光效，在 window 的 `pointerup`/`pointercancel` 收尾，避免拖出控件后留下按压状态。
- `components/M3Node.tsx:1789-1896` 的节点按压状态把形状缩至 `0.97`，松开恢复为 `1`，使用可中断的 spring；节点同时保留圆角和形状裁剪。
- `components/Preview.tsx:223-260,541-576` 预览在按下时设置 pressed，在 up/cancel/leave 时清理；点击仍在 `onClick` 中即时触发。滚动项使用 `touchAction: pan-x`，移动手势结束按压光效。
- `app/globals.css:68-76,198-205` 为普通按钮使用约 120 ms 的 transform 反馈，并在 `prefers-reduced-motion` 下取消 transition。

参考链接：[`M3Node.tsx`](https://github.com/lnkiai/m3e-canvas/blob/d4330fadd749c9cc30dec413b7cf88858dad20b5/components/M3Node.tsx)、[`Preview.tsx`](https://github.com/lnkiai/m3e-canvas/blob/d4330fadd749c9cc30dec413b7cf88858dad20b5/components/Preview.tsx)、[`globals.css`](https://github.com/lnkiai/m3e-canvas/blob/d4330fadd749c9cc30dec413b7cf88858dad20b5/app/globals.css)。

## LiteTale 实现

- `lib/widgets/novel_card_press.dart:8-75` 新增 `NovelCardPressFeedback`。它把现有卡片的 `Card` 和 `InkWell` 保留在同一组件内，按下时将整张卡片的绘制缩放到 `0.985`，目标变化使用 120 ms `Curves.easeOutCubic`，目标在手指释放或取消时立即反向，因此短按和快速反向不会等待上一段动画结束。
- `lib/widgets/novel_card_press.dart:44-70` 把按压状态层交给 `InkWell`，颜色为 `onSurface` 的 8% 并使用卡片的 `borderRadius` 裁剪；这保留 Flutter 的语义、键盘/辅助技术 tap 和默认 splash。`onTapDown`、`onTapUp`、`onTapCancel` 只维护视觉状态，`onTap` 仍由 `InkWell` 直接调用。
- `lib/widgets/novel_card_press.dart:41-57,68-70` 读取 `MediaQuery.disableAnimationsOf`。减少动画时缩放目标为 `1`、时长为零并使用 `NoSplash`，不人为延迟点击或图片请求。
- `lib/widgets/novel_card.dart:95-144` 与 `lib/widgets/novel_cover_card.dart:15-47` 只把原卡片外壳接入共享组件，封面仍作为同一个 `CachedImage` 子树挂载；没有新增 Hero、图片等待或阅读器接线。

## 验证

使用本机 Flutter 3.29.3：

- `flutter analyze --no-pub lib/widgets/novel_card_press.dart lib/widgets/novel_card.dart lib/widgets/novel_cover_card.dart test/novel_card_press_test.dart`：通过，无问题。
- `flutter test --no-pub test/novel_card_press_test.dart`：4/4 通过，覆盖释放反向、滚动取消不触发点击、减少动画关闭缩放和 splash、tap 语义。
- 未运行构建、设备操作或 profile/release 测试。第一次不带 `--no-pub` 的测试命令触发了本机插件 symlink 的 Developer Mode 前置检查，未进入测试；使用已有依赖的 `--no-pub` 命令完成了上述验证。

## 主代理视觉验收待办

1. 在发现/搜索/书架的手机网格中按住卡片，确认压缩幅度轻微，阴影和圆角没有跳变，图片首帧淡入节奏不变。
2. 快速按下后拖动列表，确认滚动接管后卡片恢复原尺寸且不触发详情；快速按下/松开多次，确认没有残留 pressed 状态。
3. 在系统减少动画开启时重复按压，确认没有缩放或 splash，但 tap 仍即时进入详情。
4. 在浅色和深色主题、窄卡片和自定义圆角下检查按压层始终留在卡片形状内，并确认卡片仍可由 TalkBack/键盘发现为可点击项。
