# LiteTale 0.0.19-dev.1 动画 QA 审查

审查对象是 `feat/android-motion` 当前工作区，审查日期为 2026-09-12。只读核对了 `AGENTS.md`、两份交接文档、动画单元测试与 Android 集成测试、安装与 APK 校验脚本，以及 `build/motion-check` 中的测试日志和 APK 校验 JSON；没有重新构建、操作设备或修改实现代码。本文件是本轮唯一新增的交付审查文档。

## 结论

当前没有发现新的交付阻断。版本与 release APK 校验记录一致；新版设备测试脚本已经把测试包的安装、启动、驱动连接和结束流程拆开，避免 `flutter drive` 接管安装失败回退或测试结束清理。新版附加运行日志以 `Leaving the application running.` 结束；root 另行核对了覆盖安装前后的 `firstInstallTime` 未变化。

动画测试的通过结论需要按下述边界表述：单元测试和设备集成测试证明了 Flutter 层状态、路由和阅读器结果，连续系统手势截图证明了一次真实 Android 预览/提交路径；取消手势、Hero 飞行画面、图片解码回调和菜单无障碍行为仍有证据缺口，不能仅凭当前 `All tests passed` 或截图文件名宣称全部已实机验收。

## 已支持的声明

- `build/motion-check/unit-tests.log` 末行是 `+60 ~2: All tests passed!`：60 项通过，2 项可选网络测试跳过。交接文档对此已如实表述；它不代表 62 项全部执行。
- `build/motion-check/device-attach.log` 从显式 `Performing Streamed Install`/`Success` 开始，随后连接已启动的 VM service，末尾报告 `All tests passed.` 和 `Leaving the application running.`。测试覆盖慢详情、ReaderPage、插图页、菜单和 Flutter 返回事件路径。
- `build/motion-check/apk-verification.json` 记录 arm64 `0.0.19-dev.1`/versionCode `2020`、x86_64 `0.0.19-dev.1`/versionCode `4020`；两者均记录签名、ZIP 完整性和 16 KB 对齐通过。`tools/verify_android_apks.py` 的 aapt、apksigner、zipalign、ZIP、ELF ABI 和 PT_LOAD 对齐检查与这些字段相符。
- `build/motion-check/system-continuous.png` 可见搜索页在连续 Android 返回手势中缩小、位移、淡出并透出发现页；这支持真实系统手势的预览/提交路径。交接文档也已说明取消仍以平台通道测试为证据。

## 需要保留的证据边界与最小修正

### QA-01：返回手势测试主要是 Flutter 通道注入

`test/app_motion_test.dart:83-99` 和 `integration_test/android_motion_test.dart:43-60` 都直接向 `flutter/backgesture` 发送 `startBackGesture`、`updateBackGestureProgress`、`cancelBackGesture`、`commitBackGesture`。这能验证 Flutter Navigator 和 `AndroidPageTransitionsBuilder` 对事件的处理，但不会执行 Android `OnBackInvokedDispatcher` 的真实触摸采样、系统动画倍率或 Activity 回调链。

最小修正是把断言名称和交付口径拆成“Flutter 平台通道取消/提交”和“真实系统连续手势预览/提交”两项；需要宣称真实取消时，再补一条能可靠生成慢速回拉后取消的设备验收记录。现有连续手势截图可以保留为提交路径证据，不应替代取消证据。

### QA-02：当前 Hero/预测返回截图不能证明中间帧

集成测试在 `integration_test/android_motion_test.dart:112-125` 点击后等待 80 ms 再截图，但 `cover-flight.png` 实际显示的仍是“动画测试列表”及两张卡片；它没有捕获可审阅的 Hero 飞行画面。预测返回段在 `:135-145` 对进度 0.2 调用 `pumpAndSettle()` 后截图，`cover-detail.png` 与 `predictive-preview.png` 的 SHA-256 都是 `397D1240E38A835A81FC8631621DEDF2E619D7B5AE719639C241003353764305`，两张图逐字节相同。因此截图文件本身没有证明预测预览发生了可见变化。

最小修正是：在手势进度更新后只做受控的 `pump` 并立即捕获中间帧，待手势提交或取消后再 `pumpAndSettle`；对 Hero 记录源/目标矩形的中间值，或对中间帧与稳定帧做像素差检查。不要用截图存在或 `BookCoverHero` widget 存在代替飞行动画断言。

### QA-03：图片测试覆盖的是 `ImageReveal` 外壳，不是解码、缓存和失败路径

`test/app_motion_test.dart:204-248` 手动把 `loaded`、`synchronous` 布尔值传给 `ImageReveal`，检查 `FadeTransition` 的透明度。它没有挂载 `CachedImage`/真实 `ImageProvider`，也没有触发首个解码帧、URL 改变、内存缓存命中或 `errorBuilder`。因此测试名中的“decoded image”“cache hits”声明超出了证据。

最小修正是增加一个假的 `ImageProvider`/`ImageStreamCompleter` 测试：分别发出首帧、同步缓存帧、失败和更换 URL，检查 `frameBuilder`、`ValueKey(url)` 和错误占位的实际结果；保留现有测试作为纯 `ImageReveal` 透明度单元测试并改名即可。

### QA-04：阅读器集成只断言最终页码，未验证 220 ms 动画和重入保护

`test/app_motion_test.dart:167-200` 对独立 `ReaderPageController` 验证了中间 `page` 和重入返回，但没有验证真正的 `ReaderPage` 手势区域、音量键事件或章节边界。设备测试 `integration_test/android_motion_test.dart:169-185` 只在点击/拖动后 `pumpAndSettle()` 再检查页码，未采样中间帧，也未在 220 ms 内连续点击。

最小修正是保留现有控制器单测，同时在 ReaderPage 集成测试中于动画中间采样一次页码/位置，并连续触发两次同向点击确认只前进一页；再补一条最后一页或第一页的边界断言。音量键若属于交付声明，应单独记录真实事件测试。

### QA-05：测试脚本的 versionCode 检查已正确，但 `-SkipBuild` 路径仍可接受同码旧 APK

当前 `tools/test_android_motion.ps1:17-37` 从 `pubspec.yaml` 得到 `0.0.19-dev.1+20`，将 x86_64 测试码计算为 `4020`，拒绝已安装更高版本，并用 `adb install -r`；`tools/test_android_motion.ps1:38-63` 再以 `start-paused` 启动并通过 `--use-existing-app --keep-app-running` 连接，当前路径不再触发 drive 的安装/卸载逻辑。

仍有一个低风险的版本保护缺口：脚本的 aapt 检查只匹配 `versionCode`（`:31-33`）。使用新加的 `-SkipBuild` 时，任何同包名、同 versionCode 但 versionName 或内容过期的 profile APK 都可能继续执行。最小修正是同时检查 `versionName='$version'`、包名 `io.github.metammy07.novels`，并在脚本日志记录 APK 路径和校验摘要；完整 release 校验仍应以 `verify_android_apks.py` 为准。

### QA-06：日志有非失败型运行时噪声，应避免写成“无异常”

`device-final.log` 记录过 `Skipped 57 frames`、`Skipped 113 frames`、VM service `request_data message is taking a long time`，并在测试通过后出现 Chromium `Renderer process ... crash detected`；新版 `device-attach.log` 仍有 `Skipped 53 frames` 和测试结束后的 Chromium renderer 错误。Flutter 测试结果随后仍为 `All tests passed`，所以这些不是本轮的测试失败，但它们足以说明当前模拟器/软件渲染环境不能支持“无卡顿”或“无运行时告警”的口径。

最小修正是把这些作为模拟器环境告警单列，继续保留“本轮未做帧率基准”的限制；若 renderer 错误在真实设备或正式验收中重复出现，再单独处理 WebView/模拟器稳定性。

## 安装与版本流程复核

Flutter 3.29.3 SDK 的 `packages/flutter_tools/lib/src/drive/drive_service.dart:278-286` 显示，普通 `flutter drive` 收尾会先停止再卸载应用；`android_device.dart:405-425` 显示安装失败时还可能卸载旧版本后重试。旧版脚本在显式 `adb install -r` 后仍调用普通 `flutter drive --use-application-binary`，所以“先 install -r 即不会自动卸载”的声明并不成立，`device-final.log` 只能证明一次测试通过，不能证明数据被保留。

当前脚本通过先检查已安装 versionCode，再显式 `adb install -r`，手动 `force-stop`/`start-paused`，轮询 VM service，最后用 `--use-existing-app --keep-app-running` 连接来规避上述两个 drive 路径；附加运行日志的收尾输出支持这项修正。后续不得把该调用改回普通 `--use-application-binary`，除非同时恢复等价的安装失败保护和不卸载收尾保护。

本审查没有把尚未生成的 `artifacts/0.0.19-dev.1` 当成缺失问题；交付包、源码快照和 SHA256 文件按 root 的最终打包流程生成即可。

## 最终交付复核（2026-09-12）

### QA-05 复核：版本保护已补齐

上一节记录的缺口已由当前 `tools/test_android_motion.ps1:31-35` 修正：aapt 元数据同时校验 `package`、`versionName` 和目标 `versionCode`，并记录测试 APK 的 SHA-256。`-SkipBuild` 仍然允许使用同名同码的旧内容，但现在至少会拒绝版本名或包名不符的 APK；最终 release 仍应以 `tools/verify_android_apks.py` 生成的校验 JSON 为准。脚本的 `adb install -r`、手动 `start-paused`、`--use-existing-app --keep-app-running` 路径与交接文档一致，未发现自动卸载回归。

### QA-07：打包目录不能复用含旧文件的目录

`build/motion-check/package_delivery.py:11` 只执行 `dest.mkdir(..., exist_ok=True)`，随后覆盖脚本列出的文件；它不会移除目标目录中旧的 `device-final.log`、`device-attach.log` 或其他历史截图。第 44-46 行又会把目标目录内的所有文件写入 `SHA256SUMS.txt`，因此在现有旧目录上直接运行，历史文件会随最终包一起交付并进入哈希清单。当前脚本只复制最终 `device-reflow.log`，这与交接文档把 `device-final.log`/`device-attach.log` 标为历史记录的口径一致，但只有在干净目标目录中运行才成立。

最小修正是把打包前置条件写死为“目标目录必须为空”，或让脚本在发现任意既有文件时直接失败；由操作员在确认路径后逐个处理旧文件，不能用递归删除。不要用当前待刷新目录的历史内容判断本次 APK 是否缺失。

### QA-08：打包前需绑定最终 APK 与校验 JSON

打包脚本会复制 release APK 和 `apk-verification.json`，但自身没有验证二者由同一次 release 构建产生，也没有重新调用 `verify_android_apks.py`。因此最终操作顺序应是完成双架构 release 构建、对这两个刚生成的 APK 运行校验并刷新 JSON，再在干净目标目录执行打包；否则可能把新 APK 与旧校验报告配在一起。脚本的源码 ZIP、tracked patch、交付元数据和 SHA256 清单的范围说明与当前 handoff 一致。

最终证据应以 `device-reflow.log` 和 `system-continuous.png` 为准：前者包含修复后安全安装路径及 `All tests passed`/`Leaving the application running`，后者支持一次连续系统手势的预览/提交。当前 release APK 和 `artifacts/0.0.19-dev.1` 尚待 root 完成最终构建/打包，本轮不把它们当前的历史时间戳或旧目录内容判为漏包。除 QA-07 的干净目录前置条件和 QA-08 的校验绑定要求外，未发现新的交付阻断。

补充说明：本文前面的“已支持的声明”仍引用 `device-attach.log` 作为历史复核材料；最终包脚本有意只带修复后的 `device-reflow.log`，因此交付包内的可复核设备日志以后一份为准。

## QA-07/08 落实确认（2026-09-12）

root 已将打包目标切换为全新的 `artifacts/0.0.19-dev.1/final`，目标目录非空时直接拒绝；旧父目录保留为历史记录，不参与最终包。`verify_android_apks.py` 的报告包含每个 release APK 的 SHA-256，打包步骤会先核对报告哈希与当前 APK，再生成交付清单。此前指出的混入旧文件和 APK/报告错配风险已由流程约束消除。
