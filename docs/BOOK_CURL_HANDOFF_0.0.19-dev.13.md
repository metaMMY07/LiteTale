# LiteTale 0.0.19-dev.13 翻页交接

工程：`D:\Projects\LiteTale`；分支：`feat/expressive-sources`；版本：`0.0.19-dev.13+32`。先看 `git status`，不要重置现有未提交的书源、UI 和阅读器工作。dev.12 的 APK 保存在 `build/releases/0.0.19-dev.12/`。

用户对 dev.12 的反馈：实际横屏画面里，背面镜像文字仍像透过纸张一样与下层文字混杂，且从右侧上、中、下起拖的折痕几乎相同。dev.13 的明确要求是**背面无字、纸张不透明**，并让折痕受起手高度和拖动中的纵向坐标影响。不要恢复背面文字或对整张纸加 `Opacity`。

实现集中在 `lib/widgets/page_curl_view.dart`：目标页在底，当前页按折痕路径裁切，最后由 `CustomPainter` 以 alpha=1 的纸色直接填充背面路径。背面不再调用 `pageBuilder`，也不使用前后页图像。只在当前页折痕处画一条窄阴影；背面略深的纸色仍是完全不透明的 RGB。`ValueNotifier<Offset>` 储存横向进度和实时纵向位置，裁切与绘制监听它；正文留在 `RepaintBoundary` 内，拖动时不重新排版。

折痕是对 PTQBookPageView 手势点模型的 Flutter 简化：记录右侧起手高度，按其位置连续过渡到上角、中线或下角，再用当前手指纵坐标与右边锚点形成近似垂直平分线；背面宽度在上、中、下起手时分别偏向对应位置。松手越过屏幕中线即提交，否则退回；速度足够高时可完成翻页。点击翻页使用点击高度，音量键使用中线。此版**没有**移植 PTQ 的完整 15 点状态机、位图网格扭曲，也没有实现 Apple Books 的横屏双页书脊。不要把它描述成像素级复刻。

参考：[组件说明](https://juejin.cn/post/7236281103221375033)、[设计思路](https://juejin.cn/post/7236636296876818491)、[原项目源码](https://github.com/FantasticPornTaiQiang/PTQFlipper/blob/main/ptqbookpageview/src/main/java/ptq/mpga/ptqbookpageview/widget/PTQBookPageViewInner.kt)。原组件要求纸张背景不透明；本工程继续使用 Flutter，并未引入 Compose 依赖或复制源码。

验证记录：

- `test/page_curl_view_test.dart` 覆盖背面不透底、竖横屏无背面文字、上中下起手几何差异、拖动途中改变纵向位置、松手完成或取消、拖动时正文不重建和点击手势透传。
- 组件视觉截图：`build/reader-curl/dev13-portrait-{top,middle,bottom}.png` 与 `dev13-landscape-{top,middle,bottom}.png`，主代理均已目视检查。
- 实际小说正文截图：竖屏 `build/reader-curl/dev13-reader-{top,middle,bottom}.png`，横屏 `dev13-landscape-reader-{top,middle,bottom}.png`。主代理逐张检查，背面无字、无下层透字，折痕起手位置有明显差异。模拟器安装版 `versionName=0.0.19-dev.13`、`versionCode=4032`。
- `flutter test --no-pub`：89 项通过、2 项可选联网测试跳过。涉及的 Dart 文件 `flutter analyze --no-pub` 无问题。APK 验证（签名、架构、ZIP 完整性、16 KB 对齐）见 `build/reader-curl/0.0.19-dev.13-apk-verification.json`。
- 120 Hz 的实际帧时间尚未在目标手机/平板测量；模拟器只能验收功能和视觉。构建脚本 `tools/build_android.ps1`，交付包与 SHA-256 见 `docs/releases/0.0.19-dev.13.md`。
