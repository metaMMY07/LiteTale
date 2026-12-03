# LiteTale 0.1.6 交接

工作目录 `D:\Projects\LiteTale`，分支 `feat/expressive-sources`。此版本继续保留 0.1.5 的轻书架令牌损坏恢复、0.1.4 图标修正及先前书源和阅读器功能。工作区原本已有大量未提交修改与历史文档；不要重置或清理它们。遵守根目录 `AGENTS.md` 的逐文件删除限制。

深浅色按钮在 `lib/pages/home/index_page.dart`；`lib/widgets/theme_reveal_host.dart` 负责捕获旧画面并用圆形裁切露出新主题。`lib/main.dart` 将它挂在 `MaterialApp.builder`，主题本身不再做整页淡入。`lib/pages/novel/theme_cubit.dart` 的 `setThemeMode` 先 `emit` 再异步保存，避免点击等待本地 I/O。

连续切换闪屏的根因：第一次动画结束时控制器停在 1.0；第二次换主题后的第一帧沿用该终点，完整新主题先露出，然后 `forward(from: 0)` 才把圆重置。现在捕获旧帧之后、设置 overlay 和切换主题之前调用 `_controller.value = 0`。`test/theme_reveal_host_test.dart` 在第二次切换的首帧检查进度；临时撤掉重置时该测试确实失败，恢复后通过。

动画时长 680 ms，`Curves.easeInOutSine`，起始半径 24 dp。此轮模拟器录屏见 `docs/qa/0.1.6/consecutive-fixed.mp4` 与同目录的 `consecutive-fixed-contact.png`；第二次切换从按钮周围的小圆开始，没有整屏闪帧。模拟器录屏帧率约 14 fps，不足以判定 120 Hz 真机流畅度；下一轮若继续调手感，请优先用真机 Profile 模式测帧时间并听取用户的触感反馈，不要依据模拟器视频宣称已达到 120 fps。

`flutter test --no-pub`：98 项通过、2 项可选联网测试跳过。`dart analyze` 对新转场组件和测试无问题；`index_page.dart` 仍有四项本轮之前就存在的静态警告。版本 `0.1.6+41` 的 arm64 与 x86_64 APK、哈希及验证报告在 `build/releases/0.1.6/`。完整发布说明见 `docs/releases/0.1.6.md`。
