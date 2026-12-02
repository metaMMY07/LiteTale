# LiteTale 0.1.7 交接

唯一工作目录为 `D:\Projects\LiteTale`，分支 `feat/expressive-sources`，版本 `0.1.7+42`。接手前检查 `git status`；本次没有重置、清理、覆盖之前 6-sol 的图标、轻书架会话恢复和主题切换修改。工作区还保留大量历史文档和未提交修改，不要把整个 diff 都归于本轮。继续遵守根目录 `AGENTS.md` 的逐文件删除限制。

## 双页阅读

用户参考图为 `D:/Tencent Files/3062278642/nt_qq/nt_data/Pic/2026-10/Ori/5fed296727a6ab6cf81d6ddb0b41f075.jpg`。横屏且窗口最短边至少 600 dp 时启用双页；手机横屏、竖屏和窄分屏保留单页。左右页独立分页，正文从左到右连续，加入中间留白、左上角章节标题、两页各自页码、左下时钟和右下当前章页码百分比。继续使用用户选定的字体、字号、阅读背景与颜色，未强制改成参考图的纹理或字体。

`lib/services/reader_viewport_layout.dart` 是分页和绘制共同使用的尺寸来源。`lib/widgets/reader_paper_view.dart` 绘制一组页面；奇数末页的右半保持空白，不重复正文或出现虚假页码。`lib/pages/novel/reader_cubit.dart` 的页码依然表示单张物理页；`reader_page.dart` 将双页视图索引映射为物理页索引，每次翻页前进或后退两页。菜单、目录、音量键、普通 PageView 和仿真翻页使用相同映射。

`lib/services/reader_position.dart` 保存正文字符位置及插图序号，直到用户实际翻页才更新。旋转和修改排版时复用原始章节内容，不再次请求网络；这样重复横竖屏切换不会不断退到前一页。窗口尺寸或安全区变化时先重新分页，防止旧正文被压进半页后溢出。

## Android 仿真翻页

`lib/widgets/page_curl_view.dart` 和 `android/app/src/main/kotlin/opensource/wild/PTQPageCurlPlatformView.kt` 传递 `isSpread`。PTQ 的实现位于 `android/ptqbookpageview/src/main/java/ptq/mpga/ptqbookpageview/widget/`。

`PTQBookPageCurlNativeView.kt` 在位图解码线程拆分左右半页，缓存两张半页而非同时持有整组和副本。`PTQBookPageViewInner.kt` 按半页宽度计算卷曲，前翻从右页向中缝，后翻从左页向中缝；翻动过程中另一侧保持静止。后翻的网格和纹理坐标同时反向，确保正面文字仍可正常阅读。纸张背面继续为空白、不透明，正面文字沿用 PTQ 网格弯曲，未改为简单平移或旋转。

连续翻页联调发现两处问题：

- 原生页面索引更新后，Compose 位图控制器未同步时会拒绝马上到来的反向点击。Dart 现在先保存待执行方向，再查询或等待 ready；ready 早于 Flutter widget 重建时，在 `didUpdateWidget` 中继续执行待翻页。原生 ready 也不再在正在翻动时宣布。旧超时回调按翻页序号隔离。
- 原先 `animateFloatAsState(1 -> 0 -> 1)` 在状态合并时可能跳过重置。现在每次动作有独立序号，使用 `Animatable` 从 0 开始并执行完整收尾。

视觉检查还发现完全水平拖动产生无限斜率，几何交点变成 NaN，中部起手直到松手才有动画。在 Loose/WMin 算法中对触点和固定点同高的情况加入 1 个物理像素的最小高度差，保持近乎垂直的卷曲线而避免退化。不要通过让截图手势稍微倾斜来规避这项回归。

## 验证入口

- `test/reader_spread_test.dart`：双页阈值、物理页映射、全部正文顺序和边界、奇数末页、旋转锚点与连续插图。
- `integration_test/tablet_reader_test.dart`：真实 ReaderPage 的双页正反翻动，上中下起手位置，横竖屏旋转、关闭和重新打开仿真翻页。
- `integration_test/ptq_curl_test.dart`：单页冷缓存首翻和重复原生正反翻页回归。
- `integration_test/reader_layout_motion_suite.dart`：合并单页与双页用例，在最后原生几何修改后一起回归。
- `tools/tablet_reader_demo.dart`：正常绑定的可交互入口，使用本地 fixture 与实际阅读器；不是用户真实书源或账号。自动测试绑定不适合在测试结束后用 adb 手势验收画面。
- `tools/capture_tablet_spread.py`：真实 Android 手势截图与像素检查，覆盖上中下的正反拖动和左右取消。中部手势是完全水平的；持指中途画面必须变化，取消后正文必须恢复原状。截图仍由主代理亲自检查。

设备测试用 `tools/test_android_motion.ps1`；保持数据覆盖安装，不卸载或降级。版本代码为 arm64 2042、x86_64 4042。构建和 APK 验证继续使用 `tools/build_android.ps1` 与 `tools/verify_android_apks.py`。产物及完整验证记录见 `docs/releases/0.1.7.md` 和 `docs/qa/0.1.7/`。

最终证据：`flutter-tests-final.log` 为 102 项通过、2 项可选联网测试跳过；`changed-files-analysis.log` 为所修改 Dart 文件无问题；`reader-device-final.log` 为最后原生代码的单页及双页整合测试通过；`final-gestures/gesture-checks.json` 八种手势全部通过。个人视觉验收说明为 `visual-review.md`。早期失败日志与截图保留用来解释定位过程，不能当作最后验收结果。`verified/` 的第一次冷启动截图曾触发冷缓存即时翻页路径，因此 `next-top` 的持指检查失败；最后缓存就绪后的全部手势证据只看 `final-gestures/`。

正式 0.1.7 的 x86_64 APK 已覆盖安装，主界面启动正常、没有进程崩溃；模拟器的屏幕尺寸和密度均已恢复。本次未创建 Git 提交或公开发布，改动与交接文件留在工作区。ARM64 与 x86_64 包、哈希和证书校验报告都已保存在 `build/releases/0.1.7/`。

本次双页适配作用于“翻页”阅读模式；“滚动”模式仍使用原有 `HtmlReaderPage`。所有书源的翻页阅读共用这套实现。

本轮测试设备为 Android 35 x86_64 模拟器，双页窗口为 1920×1358 像素、density 240。软件渲染模拟器不能代表 120 Hz 真机帧率；请勿据此承诺 120 fps。非 Android 保留既有轻量翻页 fallback，本轮半页 PTQ 卷曲适配针对 Android。
