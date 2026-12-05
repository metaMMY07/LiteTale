# LiteTale 0.1.8 交接

唯一工作目录 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`，版本 `0.1.8+43`。本轮保留已有图标、书源会话恢复、主题扩散与 0.1.7 双页 PTQ 修改，未重置工作区或删除文件。接手先检查 `git status`，不要把历史未提交内容全部算入本轮。

## 最新要求

用户截图 `D:/Tencent Files/3062278642/nt_qq/nt_data/Pic/2026-10/Ori/dc9175d8df0694be148662ef22348a01.jpg`：不要显示页码、时间、电量或类似信息，修复双页正文从底部超出屏幕。章节标题和双页布局保留；此前指定的空白不透明背面、文字曲面变形和上中下不同卷曲继续有效。

## 实现

- `lib/services/reader_typography.dart` 提供完整的 `readerBodyStyle`，固定字体、字距、字号、行高和系统粗体，并关闭默认样式继承。分页与显示必须一起使用该样式及 `StrutStyle.fromTextStyle`，否则继承的文字参数可能再次造成漏行。
- `reader_viewport_layout.dart` 记录测量时的 `TextScaler` 与 `boldText`，并按缩放后的章节标题高度预留空间；`reader_cubit.dart` 从实际 view 取得这些设置。`reader_page.dart` 在系统字号或粗体变化时触发重排，沿用字符锚点及已加载正文。
- `reader_paginator.dart` 的 TextPainter 使用同一 TextScaler 与字体样式，只接收能完整放入剩余空间的行；截开段落后重新测量前缀，处理中文标点在段末重新换行的问题。段距只在相邻段之间扣除。保留原来的短视口防无限循环、插图解析与顺序规则。
- `reader_paper_view.dart` 移除页码 footer，完整预留底部边距，正文 RichText 显式使用上述指标。`reader_page.dart` 删除时钟组件及百分比覆盖层。未使用 ClipRect 或 maxLines 来遮掉正文。
- `lib/widgets/reader_system_ui_scope.dart` 将沉浸模式绑定到阅读路由的生命周期，切章和重排不重新显示系统栏。应用恢复前台时重新隐藏，离开路由时恢复 edgeToEdge。不要放到 `_ReaderView` 的 init/dispose 中，该视图会随每次重排重建。

本轮没有更改 PTQ 原生算法。正文修复会重建页面列表和位图缓存，已有半页卷曲、左右页拆分、起手高度和取消行为沿用 0.1.7。滚动阅读仍为 `HtmlReaderPage`；本次作用于翻页阅读模式。

## 复现与检查

修复前先用应用实际字体和 1.4 倍字号复现：首组左右正文分别溢出 587 px、497 px，详见 `docs/qa/0.1.8/pre-fix-reproduction.md`。新测试 `test/reader_text_layout_test.dart` 加载实际 TTF，覆盖五组尺寸、字号、段距、行高、缩放及粗体；检查每页真实文字边界和所有字符，避免默认测试字体掩盖 CJK 换行差异。`reader_system_ui_scope_test.dart` 检查切章／重排不退出沉浸、前后台恢复及离开路由的系统栏恢复。

最终检查：108 项单元／Widget 测试通过，2 项可选联网测试跳过；修改文件静态分析无问题。`reader-device-scale14.log` 的单页／真实双页整合测试通过，实际字号为 25.2 dp（18×1.4），状态栏 top inset 为 0。fixture 先显示系统栏，生产 ReaderSystemUiScope 必须负责隐藏，不能让测试先藏好状态栏掩盖问题。

`tools/tablet_reader_demo.dart` 是可交互本地 fixture 入口；主代理亲自检查了默认字号、1.4 倍字号和三个卷曲帧。只使用 `docs/qa/0.1.8/final-gestures/` 作为手势验收，八种拖动／取消均通过。最初 `scaled-gestures/` 的首帧仍是启动图，不能据其像素差异下结论。详情见 `visual-review.md`。

模拟器测试设置为横屏 1920×1358、density 240、系统字号 1.4。完成后已恢复 1080×2400、density 420、font_scale 1.0，并保留数据安装正式 x86_64 0.1.8。主界面启动正常，运行错误日志为空。软件渲染模拟器不代表 120 Hz 真机性能；fixture 不是用户账号或真实受限接口数据。

## 交付

构建与校验默认版本已同步为 0.1.8／43，继续使用 `tools/build_android.ps1` 和 `tools/verify_android_apks.py`。Android versionCode 为 ARM64 2043、x86_64 4043；继续用 `tools/test_android_motion.ps1` 保持数据安装，不允许 Flutter 自动卸载或降级。

两个正式 APK、哈希与完整校验报告保存于 `build/releases/0.1.8/`，详见 `docs/releases/0.1.8.md`。签名证书 SHA-256 为 `583079a20081a1bedaf8c1fbdf93e92bf3cc3544e0f7246fef7b1625d9066a02`，与 0.1.7 一致。本轮未公开发布或创建提交，全部修改和交接记录留在工作区。
