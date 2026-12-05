# LiteTale 0.0.19 交接给 Luna

工程唯一工作目录：`D:\Projects\LiteTale`；分支：`feat/expressive-sources`；版本：`0.0.19+33`。当前工作区保留了此前多书源、阅读器、动效和发布工作的未提交修改，接手先执行 `git status`，不要重置。

用户本轮确认的启动器图标以其提供的书本与书签图片为参照。`tools/generate_litetale_icons.py` 生成六种配色、Android 自适应图标前景、旧版图标、设置预览图和 `docs/litetale-app-icon.svg`。书本下方两角必须完整；右上与两个下角使用相同圆角，左上角稍圆润。不要再把外轮廓画成上下均过大的圆角。自适应前景缩放系数 0.50，图案距 66/108 安全圆至少约 21 像素。`LauncherIconChannel.kt` 和 Android Manifest 中的六个 activity-alias 实现设置内切换；模拟器中从鸢尾紫切到湖水青后，系统启动器能找到并显示 `LauncherTeal`，重新安装后选择仍保留。模拟器的桌面在切换图标时会返回主屏幕。

底部导航见 `lib/widgets/fluid_navigation_bar.dart`：选中胶囊先伸展到目标，后缘跟上并收拢。应用保持原来的 IndexedStack；默认 InkWell 矩形按压底色已去掉，实际中途帧 `build/nav-motion-final-mid.png` 和落点帧 `build/nav-motion-final-end.png` 已由主代理目视检查。发现页搜索框的边界样式在 `lib/theme/material_you.dart`，实机尺寸模拟器截图 `build/litetale-0.0.19-screen2.png` 已目视检查。

此前完成的 Android 原生 PTQBookPageView 翻页在 `android/ptqbookpageview/`、`android/app/src/main/kotlin/opensource/wild/PTQPageCurlPlatformView.kt`、`lib/widgets/page_curl_view.dart` 和 `lib/pages/novel/reader_page.dart`。空白、不透明背面；右侧上、中、下起手曲线不同；默认关闭，可在阅读设置开启。完整历史见 `docs/BOOK_CURL_HANDOFF_0.0.19-dev.13.md` 和 `docs/releases/0.0.19.md`。设备集成测试 `integration_test/ptq_curl_test.dart` 此前通过；本次 APK 的 DEX 检出 `PTQBookPageViewConfig`、`PTQBookPageViewState` 与 `litetale/ptq_curl` 通道。

发布包在 `build/releases/0.0.19/`，arm64 给常规 Android 手机/平板，x86_64 给模拟器。SHA-256 在同目录的 `SHA256SUMS.txt` 与 `docs/releases/0.0.19.md`。`flutter test --no-pub`：89 项通过、2 项可选联网测试跳过；相关 Dart 文件 `flutter analyze --no-pub` 无问题；`tools/verify_android_apks.py` 检查签名、ZIP、架构与 16 KB 对齐通过。x86_64 包已在 Android 35 模拟器安装、启动并检查图标及导航。120 Hz 真机帧时间尚未测量。当前 release 构建沿用项目的调试证书签名，后续正式分发应配置独立发布密钥。
