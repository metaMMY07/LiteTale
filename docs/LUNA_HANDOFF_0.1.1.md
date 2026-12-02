# LiteTale 0.1.1 交接给 Luna

项目唯一工作目录是 `D:\Projects\LiteTale`，分支 `feat/expressive-sources`，版本 `0.1.1+36`。当前工作区含此前多书源、阅读器、主题、图标和动效的未提交修改；接手先检查 `git status`，不要重置或覆盖。0.1.0 的交接见 `docs/LUNA_HANDOFF_0.1.0.md`。

本版处理用户反馈的曲面翻页卡顿与点击、滑动不灵敏。Flutter 侧在 `lib/widgets/page_curl_view.dart` 按当前页、邻页顺序截取页面；新书初次位图尚未就绪时，点击或短横滑立即更新正文，随后待原生缓存就绪使用 PTQ 曲面动画。快速连续触发以乐观页码计算，避免 Flutter 父组件还没重建时倒退错页。页面截图交给 Android 缓存后移除低透明度的 Flutter 副本。`AndroidView` 具有稳定 key，防止截图页数量变化时平台视图销毁、旧 MethodChannel 报 `MissingPluginException`。旋转或窗口大小变化时清空旧尺寸位图并重新截取。

原生组件在 `android/ptqbookpageview/`。`PTQBookPageCurlNativeView.kt` 在位图齐全且已绘制页码与逻辑页码一致后才接受原生翻页；`PTQBookPageBitmapController.kt` 直接使用 Flutter 截图位图，避免原生 Compose 再重复生成三张。`PTQBookPageViewInner.kt` 移除原手势额外等待，缩短进入、收尾与点击动画，复用绘制对象并减少曲面网格计算的临时分配。高分辨率网格目标约 1700 顶点；尝试降到 900 顶点没有改善模拟器帧耗时且削弱文字精度，已撤回。原有曲面文字、空白不透明纸背均保留。第三方来源和许可见 `THIRD_PARTY_NOTICES.md` 与 `android/ptqbookpageview/NOTICE`。

验收：`integration_test/ptq_curl_test.dart` 在 Android 35 x86_64 profile 模拟器通过，覆盖首次快速前后翻及原生缓存就绪后的连续前、后、前翻；`flutter test --no-pub` 89 项通过、2 项可选联网测试跳过；相关 Dart 静态检查通过。测试夹具 `tools/ptq_visual_demo.dart` 的拖动中途和完成后截图已由主代理目视检查，见 `docs/qa/0.1.1/`。构建与 APK 校验结果见 `docs/releases/0.1.1.md`。

限制：该模拟器只有 60 Hz，四次 1.5 秒滑动的帧统计在 `build/qa/curl-perf-final.txt`；中位 36 ms、90 分位 93 ms，仍有明显丢帧，不能宣称已达 120 FPS。模拟器初次 Compose JIT 编译也会造成约 1 秒停顿，用户设备的表现需要用 120 Hz 真机复测。若继续优化，先抓真机 FrameTimeline 和 CPU/GPU trace，区分 `drawBitmapMesh`、路径裁剪与平台视图合成瓶颈，避免只凭模拟器数据削弱文字效果。曲面模式仍由用户自行开启，普通翻页方式不受影响。

发布沿用 `tools/build_android.ps1`、`tools/verify_android_apks.py`，arm64 给常规 Android 手机和平板，x86_64 给模拟器。发布包使用 `lib/main.dart`；`tools/ptq_visual_demo.dart` 和 `integration_test/ptq_curl_test.dart` 的 APK 只是测试夹具。APK 当前仍用项目调试证书签名，公开分发前需专用发布签名。遵守 `AGENTS.md` 的文件删除禁令和工作区约定。
