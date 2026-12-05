# LiteTale 0.0.19-dev.8 无额外动效交接

工作目录 `D:\Projects\LiteTale`，分支 `feat/expressive-sources`，版本 `0.0.19-dev.8+27`。这是用户在 dev.7 后要求“恢复最初的无动画”的版本。此前 dev.1–dev.7 的未提交书源、图片与性能修改均保留；没有 reset、清空目录、卸载应用、提交或推送。接手时先读本文件，再读 `EXPRESSIVE_SOURCES_HANDOFF_0.0.19-dev.6.md`。

## 动效取舍

- 网格和详情封面的首帧不再 `AnimatedOpacity`：加载中显示固定占位，解码完成直接显示。保留 Flutter 解码回调、按卡片宽度缓存、书源专属请求头与 Wenku8 图片缓存恢复。
- 书籍卡片使用最初的 `Card + InkWell`，撤下整卡缩放与自定义按压色层。原生 InkWell 点击反馈和平台默认 Material 页面转场仍存在；没有强改所有路由或触摸滚动的系统行为。
- 点击屏幕区域和音量键翻页都使用 `jumpToPage`，保留 PageView 手指拖动、页码同步、快速重新分页保护与历史进度修复。
- 普通阅读菜单直接出现/消失；两个阅读器的目录打开时直接定位当前章节，不再执行 250–300 ms 的自定义滑入/滚动。
- `lib/widgets/novel_card_press.dart`、`lib/widgets/reader_controls_transition.dart` 和对应的旧按压测试已按单个明确路径移除。历史动效交接文档和 dev.7 APK 留存为历史，不再代表当前行为。

推荐页仍使用 dev.7 的单一 sliver viewport，避免回到嵌套 shrink-wrap 网格。三书源选择、各自账号/收藏/历史、主题配色、搜索与插图请求修复未改。自动滚动阅读是用户主动启用的阅读功能，本轮没有删除。

## 验证与限制

- `flutter test --no-pub`：70 项通过，2 项可选网络用例跳过。测试覆盖首帧无透明度动画、缩略图尺寸解码、无共享封面飞行、点击翻页立即到目标页、书单按需加载及既有搜索/书源隔离。
- 相关 Dart 文件 analyze 无编译错误；阅读器文件仍有上一版已存在的弃用/未使用变量提示，不能表述为整仓零告警。
- Android x86_64 profile 集成测试 2 项通过，截图确认本地测试封面、插图和阅读菜单正常。两份 release APK 已构建，并通过签名、ZIP 完整性、ABI 与 16 KB 对齐检查；x86_64 release 在模拟器原位覆盖安装，`firstInstallTime=2026-09-11 19:23:03` 保持不变。
- 发行版发现页实测有 1 本远端封面仍显示错误图标；其余可见封面在网络请求完成后显示。这轮撤动效没有修复该远端资源，不能宣称所有书源图片正常。截图与模拟器测试也不等于用户真机流畅度保证。

Android 构建工具位于 `D:\CodexToolchains`，SDK 在 `D:\Codex-Migrated\Android\Sdk`。`tools/test_android_motion.ps1` 以更高版本码原位安装并禁止自动卸载，后续设备验收沿用该流程。用户要求将项目留在 D 盘并交接 Luna；交付目录与 SHA256 清单见 `artifacts/0.0.19-dev.8/final`。
