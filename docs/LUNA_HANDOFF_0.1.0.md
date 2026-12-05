# LiteTale 0.1.0 交接给 Luna

工作目录为 `D:\Projects\LiteTale`，分支为 `feat/expressive-sources`。当前工作区保留了此前多书源、阅读器、动效和图标工作的未提交修改。接手先查看 `git status`；不要重置或覆盖这些修改。版本为 `0.1.0+35`。

本版针对用户提供的横屏翻页截图修复折痕附近的破碎文字、文字叠加。原生绘制位于 `android/ptqbookpageview/src/main/java/ptq/mpga/ptqbookpageview/widget/PTQBookPageViewInner.kt`：下一页先绘制，当前页的位图网格避开下一页和不透明空白背面；每次网格绘制前清除阴影 shader，横竖网格使用等间距，并开启位图过滤。Flutter 侧 `lib/widgets/page_curl_view.dart` 的截图页须继续绘制供 `RepaintBoundary.toImage` 使用，但在初始页面截图缓存完成、准备插入 Android 平台视图时仅以极低透明度合成，避免双层正文透出。透明度不能直接降为 `0.001`：Flutter 会将其舍入成 0，使截图页不再绘制，导致原生翻页无法初始化。

验收夹具是 `tools/ptq_visual_demo.dart`，抓帧脚本是 `tools/capture_ptq_turn.py`。横屏深色、密集中文页面，从右侧上、中、下三个高度斜向拖动后的中途帧见 `docs/qa/0.1.0/`。已由主代理目视核对：折角随起手点变化，背面为空白且不透明，折边无破碎/重叠文字，松手后能翻页。纯水平 ADB 滑动可能保持接近平直的折边；检查曲面需给出纵向位移。测试夹具 APK 与正式发布包是不同入口，正式包使用 `lib/main.dart`。

发布构建使用 `tools/build_android.ps1`，校验使用 `tools/verify_android_apks.py`。arm64 包供常规 Android 手机和平板，x86_64 包供模拟器；产物位于 `build/releases/0.1.0/`，校验值以同目录的 `SHA256SUMS.txt` 为准。`flutter test --no-pub` 通过 89 项、跳过 2 项可选联网测试；相关 Dart 静态检查无问题。两个包的签名、ZIP 完整性、ABI、16 KB 对齐都通过；x86_64 正式包已在 Android 35 模拟器覆盖安装并启动，系统报告 `0.1.0` / versionCode 4035，未出现启动崩溃。模拟器显示分辨率和密度已恢复默认。

项目当前 release 构建仍使用调试证书；后续公开分发应配置专用签名密钥。120 Hz 真机帧时间尚未测量，不要据模拟器截图宣称达到 120 FPS。此前图标、多书源、主题及导航背景见 `docs/LUNA_HANDOFF_0.0.19.md`，PTQ 来源及许可见 `THIRD_PARTY_NOTICES.md` 和 `android/ptqbookpageview/NOTICE`。
