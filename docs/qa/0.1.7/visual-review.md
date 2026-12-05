# 0.1.7 视觉验收

主代理亲自检查 Android 35 模拟器的真实触摸截图，入口为 `tools/tablet_reader_demo.dart`，使用生产 ReaderPage 与原生 PTQ 组件、本地离线章节。字体和背景来自应用阅读设置；未用真实账号或网站内容作本轮视觉测试。

最终证据只使用 `final-gestures/`。相同代码的早期截图目录保留用于定位；此前 `final-cancel-left-after.png` 是并行测试 APK 覆盖安装导致的桌面画面，不是阅读器取消手势的最终结果。

- `final-spread-idle.png`：左右两张独立页面、正文顺序、中间留白、左侧章节标题与两页页码；页脚的时钟和当前章进度可读。
- `final-next-top-fold.png`、`final-next-bottom-fold.png`：卷曲从右页的相应角开始；左页保持静止；正面文字沿卷曲网格弯曲；纸背是空白且不透明。
- `final-previous-top-fold.png`、`final-previous-bottom-fold.png`：从左页反向卷曲，右页保持静止，正面文字方向正常。
- `final-next-middle-fold.png`、`final-previous-middle-fold.png`：完全水平持指时已显示近乎垂直的纸背和卷曲阴影，不再等松手才开始画面变化。
- 两侧取消手势的 before/after：页码与正文恢复原位，未停留在折页中间。

`gesture-checks.json` 对八种手势的持指区域和结束正文区域进行像素比较，全部通过。开始和结束的截图检查不包含可能跨分钟更新的页脚时钟，避免假失败。脚本等缓存就绪后测试真实原生手势；冷缓存首次点击另由 `reader-device-final.log` 的 PTQ 用例覆盖，结果是立即通过 Flutter 正文切换，不等待位图读取。

设备物理窗口 1920×1358、density 240。模拟器使用软件渲染，截图与测试不能证明 120 Hz 真机帧率。横竖屏正文位置和翻页开关由同一个最终设备测试覆盖。
