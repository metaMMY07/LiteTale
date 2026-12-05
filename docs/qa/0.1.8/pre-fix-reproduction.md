# 修复前复现记录

用户截图：`D:/Tencent Files/3062278642/nt_qq/nt_data/Pic/2026-10/Ori/dc9175d8df0694be148662ef22348a01.jpg`。右页正文延伸到屏幕外；状态栏、页码与百分比不符合本次需求。

修复前 `ReaderCubit` 使用 `TextPainter` 的默认 `TextScaler.noScaling` 分页，但 `ReaderPaperLeaf` 的 `Text` 默认继承系统字号缩放。测量与实际文字大小不同。正文还继承了周围的默认文字样式，行支柱未明确字号。

先新增 `test/reader_text_layout_test.dart`，通过 `FontLoader` 加载应用的 `LXGWNeoZhiSongPlus.ttf`，使用长短不一的中文段落、混合标点和 1.4 倍系统字号。在修改生产代码前执行测试：第一页左、右正文 Column 分别报告 **587 px 和 497 px** 的 `RenderFlex` 底部溢出，测试失败。以上为测试逻辑像素，不是用户截图上的测量值。

最终回归扩大至五组横竖屏／分屏尺寸、1.0／1.2／1.4／2.0 倍缩放、不同字号、段距、行高和系统粗体。逐页核对实际 RenderParagraph 的底边和所有字符的显示顺序；不能用裁切或省略行数让测试通过。测试中加载实际字体，避免 Ahem 默认测试字体掩盖中文换行差异。

系统栏范围参考 Flutter 官方 [SystemUiMode 迁移说明](https://docs.flutter.dev/release/breaking-changes/default-systemuimode-edge-to-edge) 和本机 3.29.3 SDK 源码；具体隐藏效果以本轮 Android 模拟器截图和 window 状态为准。
