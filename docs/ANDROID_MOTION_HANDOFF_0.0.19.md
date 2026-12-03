# LiteTale Android 动画交接 · 0.0.19-dev.1

主工程 `D:\Projects\LiteTale`；基线 `5ecf52c`，新分支 `feat/android-motion`。
用户本轮要求改善原生 Android 动画手感。本轮不扩展书源，不修改账号协议。
已有 `docs/OPTIMIZATION_REVIEW_0.0.18.md` 保持原样，没有把其中其他建议当作本轮任务。

## 实现

- Manifest 开启 `enableOnBackInvokedCallback`。`theme/app_motion.dart` 组合 Flutter 3.29.3 自带的预测性返回与 Fade Forwards：SDK 负责系统手势监听、进度、取消、提交；普通跳转使用横向淡入淡出。3.29.3 的 PredictiveBack 默认回退仍是 Zoom，因此普通跳转时把外层 SDK 动画固定在完成帧，只让内层 Fade Forwards 动画运行；手势期间反过来。不修改 Flutter SDK，无新增依赖。
- `ReaderPageController` 为点击和音量键提供 220 ms easeOutCubic 翻页。动画及拖动过程中忽略叠加翻页，防止长按/连点越过章节边界。普通滑动仍由 PageView 处理；每页页码按该页索引显示，避免动画过程中两页页码同时改变。
- 阅读菜单使用 180 ms 上方滑入和淡入，退出反向播放；隐藏时不接收点击，不出现在无障碍语义中。
- 普通页面转场显式采用 300 ms，作为频繁浏览的产品选择，不采用 SDK Fade Forwards 的 800 ms 默认值。
- 修复重新分页的异步页码回退：正文响应后读取最新位置，分页结果变化时通过 `ObjectKey(state.pages)` 重建阅读视图及控制器；缩页时同步夹取可见页码和保存的阅读进度。普通翻页保留同一 pages 列表，不重建控制器。
- 图片改为按首个解码帧触发 180 ms 淡入，适配没有下载进度事件的自定义 ImageProvider。内存缓存命中直接显示，图片 URL 改变重新建立淡入状态，加载失败保留错误占位。
- `NovelCoverCard` 到详情使用 Hero。Tag 属于卡片实例，同一本书多次出现或跨源相同 ID 都不会重复。导航时传入封面预览，详情首帧、加载失败和加载成功均有目标封面。旧的 String novelId 导航仍兼容。
- 响应系统 `MediaQuery.disableAnimations`：页面、点击翻页、图片、阅读菜单取消自动动画；Hero 禁用。预测性返回的导航取消/提交仍有效。

## 验证与运行

```powershell
# 使用 tools/build_android.ps1 的工具链环境
flutter test --no-pub
powershell -ExecutionPolicy Bypass -File tools/test_android_motion.ps1
powershell -ExecutionPolicy Bypass -File tools/build_android.ps1
```

- `test/app_motion_test.dart`：普通页面转场位移、预测手势取消/提交并保留输入、减少动画模式、翻页中间帧与重入/销毁、图片首帧淡入及缓存命中、重复书籍卡片的 Hero 返回。
- `integration_test/android_motion_test.dart`：使用本地慢响应 fixture 验证实际详情首帧封面、图文阅读器、菜单和返回手势。测试代码使用独立书籍 ID，结束后清理该记录，不执行账号退出/清空搜索/切换活动源。安装工具的副作用见下面说明。
- 过程日志及设备截图位于 `build/motion-check`，最终交付为全新目录 `artifacts/0.0.19-dev.1/final`。父目录早期文件保留作历史记录；不要将其当作最终交付。打包拒绝非空目标目录，并匹配校验 JSON 中的 APK SHA256，避免混入旧文件或旧报告。
- 本地全套 60 项通过，2 项可选网络测试跳过；新增动画相关文件静态检查无问题。旧阅读器文件仍有原有 deprecated/unused/print 提示，不代表整仓零提示。
- Android 15 x86_64 最终 profile 集成测试通过，包含 SDK 接管返回手势断言、按系统减少动画标志检查预览位置、取消后页面/阅读位置保留、提交返回、慢详情封面、真实 ReaderPage 的文字/插图翻页及菜单。
- 修复后的最终设备回归见 `device-reflow.log`：23 秒测试通过并保留应用运行，覆盖延迟重新分页期间继续翻页、controller 与状态同步、缩为一页后的历史进度归零。该轮 firstInstallTime 仍为 `2026-09-11 19:23:03`，安装版本 4020 / 0.0.19-dev.1。`device-final.log`、`device-attach.log` 为修复前的历史运行记录。
- 最终 release 双架构构建完成。ARM64 versionCode=2020，x86_64=4020；签名、LiteTale 名称、版本、Manifest 预测性返回开关、ZIP 完整性、原生库和 ZIP 的 16 KB 对齐均通过。x86_64 release 以 `adb install -r` 覆盖成功并冷启动。
- release 系统手势实测：模拟器原 `enable_back_animation=0`，设为 1 并重启后，单次连续 `adb shell input swipe 1 1200 500 1200 4000` 的中段截图可见搜索页缩小、位移、淡出并透出发现页，松手返回发现页。证据 `system-continuous.png`。独立多次 `input motionevent` 的回拉注入未稳定复现取消，因此“取消保留”以平台通道集成测试为证据，不声称物理回拉手势已验收。
- 模拟器软件渲染期间出现过 System UI 无响应提示，并在重启后恢复。未做帧率基准，不能把截图或测试通过当作真机流畅度保证。

## 后续注意

- Luna xhigh 的两份独立复核保存在 `LUNA_MOTION_REVIEW_0.0.19.md` 和 `LUNA_MOTION_QA_0.0.19.md`。前者指出的重新分页问题已修复并增加设备回归；300 ms 时长已明确写入代码。后者指出的安装包检查已补充包名、versionName 与 SHA256 日志。
- 交付复核 QA-07/08 已由主代理落实：使用全新 final 目录并拒绝非空目标，APK 校验报告增加 SHA256，打包校验当前二进制与报告一致。最终 release 再次完成安装、首页→搜索→返回首页检查，UI 树证据 `release-home.xml` / `release-search.xml` / `release-return.xml`。
- 证据边界：`cover-flight.png` 不能单独证明 Hero 中间帧；`predictive-preview.png` 曾与详情截图相同，不用它证明系统页面跟手。系统连续手势以 `system-continuous.png` 为证；取消/状态保留以测试断言为证。ImageReveal 单测验证组件状态，未完整覆盖网络解码、缓存及失败管线。日志存在模拟器跳帧与运行警告，不声称零掉帧。

- 本轮首次设备测试使用 universal profile versionCode=19，低于模拟器已安装 split release 的 4018；Flutter drive 自动卸载重装，清除了该模拟器原有应用数据（含保存的测试登录）。之后还确认 drive 默认结束流程也会卸载应用。两项副作用均已向用户说明；手机应用和工程未受影响，不能声称模拟器旧会话仍保留。
- 后续统一使用 `tools/test_android_motion.ps1`：测试包版本号对齐 x86_64 release，检查已安装版本，显式 `adb install -r` 成功后以 start-paused 启动，读取该进程 VM 服务地址，并用 `--use-existing-app --keep-app-running` 连接。完全绕过 drive 的安装/卸载路径。新版脚本已实际通过全部设备测试，日志 `device-attach.log` 以 `All tests passed` 和 `Leaving the application running` 结束；测试前后 firstInstallTime 同为 `2026-09-11 19:23:03`，确认没有重装清空。结束后又以 `adb install -r` 恢复最终 release 包。

- 当前兼容层针对 Flutter 3.29.3。升级 SDK 时先检查 PredictiveBack 的 fallback；新版本如果已经默认 Fade Forwards，应移除兼容组合并重跑手势取消/提交测试。
- Luna 最终复查确认 P1 已解决、无新增阻断。保留的时序边界：重新分页若恰好在翻页动画触发 `onPageChanged` 之前完成，重建 controller 可能取消该次尚未完成的翻页；这一精确时序未做独立设备回归。
- Shared cover 入口覆盖使用 NovelCoverCard 的发现、分类和搜索列表；其他不经过该卡片的书架/历史入口使用统一页面转场。
- 设备测试为 Android 15 x86_64 模拟器；各品牌真机、不同刷新率、系统手势导航和系统动画倍率仍建议安装后验收。本轮不声称测得帧率提升。
- 只生成测试包，未发布 GitHub release。账号、书源隔离及原有阅读功能须继续保留。

参考协议文档：[Flutter 预测性返回](https://docs.flutter.dev/platform-integration/android/predictive-back)。实现以本机 Flutter 3.29.3 源码为准，在线最新文档的默认转场与该版本不同。
