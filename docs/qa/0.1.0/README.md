# 0.1.0 曲面翻页视觉验收

用 `tools/ptq_visual_demo.dart` 的深色、横屏、密集中文测试页，在 Android 35 模拟器上从右侧上、中、下三个高度斜向拖动。`tools/capture_ptq_turn.py` 在手势未结束时抓取中途帧：

- [上方起手](top-mid.png)
- [中部起手](middle-mid.png)
- [下方起手](bottom-mid.png)

三处折角随起手高度变化；可见正文在折边终止，下一页和空白不透明的背面没有出现此前截图中的破碎字片、双层叠字。松手后翻到下一页。以上为模拟器视觉检查，不代表已测量 120 Hz 真机帧时间。

复现需构建 `-t tools/ptq_visual_demo.dart` 的测试应用；正式 APK 仍以 `lib/main.dart` 为入口。录制前模拟器为便于抓帧临时设置了 720×1600、280 dpi，检查后已恢复默认显示设置。
