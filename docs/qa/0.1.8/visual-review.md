# 0.1.8 阅读页视觉验收

主代理已直接查看原始 Android 截图，未用图像处理修改应用画面。测试设备为 Android 35 x86_64 软件渲染模拟器，横屏 1920×1358、density 240。

- `final-gestures/final-spread-idle.png`：1.4 倍系统字号的实际双页正文。左右末行均在底部留白之上，章节标题和中缝保留，没有页码、百分比、时钟或状态栏。
- `final-gestures/final-next-top-fold.png`：右页上角卷曲，正面文字随纸张变形，左页不动；背面空白、不透明。
- `final-gestures/final-next-middle-fold.png`：完全水平中部拖动，在松手前已有近乎竖直的折痕。
- `final-gestures/final-previous-bottom-fold.png`：从左下角反翻，左页曲面文字正常，右页不动。
- `default-spread.png`：在同一阅读器中把系统字号恢复到 1.0 后，重新分页的文字仍完整留在左右页面内；原来第 4 段的正文锚点出现在右页，没有回到另一章。
- `reader-window-bars.log`：Android window 的 statusBars 与 navigationBars 均为 `visible=false`。阅读页返回应用时恢复系统栏由生命周期单测覆盖；正式包主界面另行保存启动截图。

`final-gestures/gesture-checks.json` 的上、中、下正反拖动及左右取消八项均通过持指和收尾像素检查。像素差异只验证动作和恢复，视觉结论仍由上述人工检查作出。单页冷缓存首翻与真实双页的旋转、动画开关由 `reader-device-scale14.log` 的设备测试覆盖。

最初的 `scaled-gestures/` 在应用冷启动 3 秒后开始，idle 仍是启动图；首组像素差异可能来自启动画面切换。这一组不能作为最终手势验收依据，保留用于说明测试时序。等实际正文与缓存就绪后重做的有效手势证据只看 `final-gestures/`。

fixture 只提供本地长短不同的中文段落，使用实际 ReaderPage、字体、分页和 Android PTQ 卷曲。未用用户账号，也不能据此声明任一受限书源接口已通过本轮测试。软件渲染模拟器不能验证 120 Hz 真机帧率。
