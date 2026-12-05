# LiteTale 0.0.19-dev.9 水平页面转场交接

工作目录 `D:\Projects\LiteTale`，分支 `feat/expressive-sources`，版本 `0.0.19-dev.9+28`。本版以 dev.8 为基础，只替换全屏页面之间的路由转场。此前所有书源、图片、阅读、缓存及书单性能改动仍在未提交工作区中；没有 reset、清空目录或卸载应用。接手时先看本文件，再看 `NO_MOTION_HANDOFF_0.0.19-dev.8.md`。

## 交互范围

- `lib/theme/horizontal_page_transitions.dart` 提供统一 `PageTransitionsTheme`；Android 和其他目标平台的 `MaterialPageRoute` 使用同一 `HorizontalCoverPageTransitionsBuilder`。
- 新页面以 `Offset(1, 0)` 从屏幕右边进场并覆盖静止的旧页面；pop 逆向从左向右退出，旧页面原位显露。只使用 `SlideTransition`，没有 opacity、scale、Hero 或次级页面位移动画。
- `materialYouTheme`、主应用浅色与深色主题都接入此转场。`Navigator.pushNamed`、直接 `MaterialPageRoute`、替换路由的全屏页面均走同一主题机制。首个启动路由不入场滑动。
- 240 ms 在 120 Hz 下约 29 帧，使用前段响应快、末段减速的曲线。它是时间与绘制成本设计，不是真机稳定 120 fps 的保证。
- 用户明确将确认弹窗和底部菜单排除在本次范围外；它们、页内标签、底部导航的内容切换与阅读器翻页保留各自交互。dev.8 移除的封面淡入、按压缩放和阅读器菜单滑入不恢复。

## 验证与限制

`test/app_motion_test.dart` 检验命名路由与直接 `MaterialPageRoute` 的进入、返回轨迹、旧页面位置与无淡入，并以 1920 × 1358 横屏视口核对完整屏宽位移；完整单元/组件测试 72 项通过、2 项可选网络测试跳过。相关 5 个 Dart 文件静态分析零问题。Android x86_64 profile 集成测试 2 项通过；进入与返回的中间帧截图已目视核对：两页同时可见，旧页保持静止，新页在右侧进出。release x86_64 APK 在模拟器原位覆盖安装，版本码 4028，首次安装时间未变，设置页可正常打开。测试模拟器 `dumpsys display` 仅列出 60 Hz 模式，不能用它声称真机已稳定 120 fps。模拟器重启后公开书源域名 `lnovel.tw` 的 DNS 查找失败，发行版发现页的实时书单未能在该网络环境验收；本地 fixture 转场测试正常。个别远端封面错误仍未在本轮修复。

工具链 Flutter 3.29.3 位于 `D:\CodexToolchains`，Android SDK 位于 `D:\Codex-Migrated\Android\Sdk`。设备测试入口 `tools/test_android_motion.ps1` 会检查版本并原位安装。产物及 SHA256 清单见 `artifacts/0.0.19-dev.9/final`。
