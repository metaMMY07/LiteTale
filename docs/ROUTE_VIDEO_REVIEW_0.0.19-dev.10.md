# LiteTale 0.0.19-dev.10 真机录屏复核与路由交接

工程在 `D:\Projects\LiteTale`，分支 `feat/expressive-sources`，版本 `0.0.19-dev.10+29`。接续 `ROUTE_SLIDE_HANDOFF_0.0.19-dev.9.md` 的未提交工作区；没有重置或覆盖已有书源、图片及阅读修改。dev.9 交付文件保留原位。

## 录屏证据

用户录屏 `D:\Tencent Files\3062278642\nt_qq\nt_data\Video\2026-09\Ori\70f4fb9f7b059d702777af2a5f4e263f.mp4` 中，约 1.565–1.632 秒的详情进入帧两侧同时露出书单，约 3.268 秒的返回帧有半透明叠层；它们看上去不像明确的水平覆盖。Luna 独立只读复核在 `build\video-review\` 留下抽帧和 `timing.json`：录屏时间戳存在大段跳跃与混帧，不能只凭这些帧断言应用实际使用了 Zoom 或 Fade。当前 dev.9 x86_64 发行包在模拟器“我的→关于”的直接录屏能看到正常水平滑入，因此真机与模拟器的差异仍需目标设备复验。

## 本版变更

- `lib/theme/horizontal_page_transitions.dart` 增加 `HorizontalCoverPageRoute`。它直接实现全屏页的转场，不再只依赖 `ThemeData.pageTransitionsTheme`；布局仅做左右位移，上一页静止，不使用透明度或缩放。
- `lib/main.dart` 的命名页面统一由该路由创建；原来直接创建 `MaterialPageRoute` 的全屏跳转也统一改为该路由。弹窗、底部菜单、页内标签和底部导航未改。
- 时长为 300 ms，曲线为 easeOutQuad / easeInQuad，以减少前段快速冲过大半屏的观感；页面内容置于 `RepaintBoundary`，便于位移时复用绘制结果。这是为高刷新率降低单帧工作的设计，非 120 fps 实测保证。
- `test/app_motion_test.dart` 增加宿主主题仍为 Zoom 时的路由测试；Android 集成测试核验真实应用的小说详情路由类型。

## 验证与限制

Flutter 组件测试 73 项通过、2 项可选网络测试跳过；`main.dart`、路由代码和对应测试静态分析零问题。Android x86_64 profile 集成测试 2 项通过，真实应用的详情路由确认为 `HorizontalCoverPageRoute`；进入和返回的中间帧截图已目视确认页面以清楚的竖直边界水平覆盖。arm64 与 x86_64 release APK 均通过版本码、同一签名、ZIP 完整性和 16 KB 对齐检查。x86_64 release 在模拟器原位覆盖安装，首次安装时间未变；“我的→关于”发行版录屏也确认进入和返回为水平位移。模拟器仅支持 60 Hz，用户目标真机 120 Hz 的流畅度仍需该设备验收。真机原视频来自 QQ，丢帧和混帧会影响视觉判断，最终仍以用户设备实际安装的 dev.10 包为准。
