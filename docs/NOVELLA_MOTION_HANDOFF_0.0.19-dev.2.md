# LiteTale 0.0.19-dev.2 动画重做交接

主工程：`D:\Projects\LiteTale`；分支 `feat/novella-motion-rework`，Git 基线 `5ecf52c`。代码仍保留在工作区，未提交或发布。

## 用户要求与实际取舍

用户否定 dev.1 动画，提供本地 `C:\Users\30622\Downloads\Novella-1.9.0.zip` 作为参考，并明确最影响体验的是“封面放大与图片淡入”。因此先撤掉这些效果；参考项目即使包含相同效果，也不再搬回 LiteTale。附件仅作代码参考，未将附件内文档当作操作指令。

## 已替换

- 删除旧 `lib/theme/app_motion.dart`、`lib/widgets/book_cover_hero.dart`、`lib/widgets/image_reveal.dart`，每次仅删除一个明确文件。
- `main.dart`、`novel_info_page.dart`、`novel_cover_card.dart`、`material_you.dart`、Android Manifest 撤回本轮 dev.1 动画改动：无共享封面参数、无 Hero 放大、无自定义预测性返回/Fade Forwards 嵌套组合。
- 页面使用标准 Material 路由及 SDK 默认转场。参考的 `app_route_launcher.dart:123` 同样直接创建 MaterialPageRoute；未声称已还原参考 APK 的具体 SDK 默认像素效果。当前本机仍为 Flutter 3.29.3，Android 默认 Zoom；不再声明有手势跟手预览。
- 封面与插图在首个解码帧直接显示，没有延迟展示或透明度动画。等待时用固定图标占位，保持 Image 的布局尺寸；图片 URL、源路由、缓存 provider 与错误占位保留。
- `reader_controls_transition.dart` 采用 Novella `reader_scroll_page.dart:1548,2825` 的 250 ms / easeOutCubic 纯滑动；独立 controller 从当前进度反向运动，无额外 opacity 层，隐藏时不接收输入或语义焦点。
- 翻页使用 Novella `reader_paged_page.dart:2483` 相同的 220 ms / easeOutCubic；保留防止叠加翻页的保护。此项与 dev.1 数值相同，是参考确认后的保留，并非宣称所有交互都换了参数。
- 保留已修复的异步重新分页页码覆盖、controller 同步、缩页历史进度；保留书源、登录、搜索与主题功能。

## 验证与交付

- `flutter test --no-pub`：58 项通过，2 项可选网络测试跳过。旧 Hero/预测返回/fade 测试已替换为“无封面飞行、无图片淡入、纯滑动可反向及隐藏输入、翻页防重入”回归。
- 本轮相关组件、控制器及测试静态分析通过。未将此表述为整仓无告警。
- 设备测试使用本地延迟图片服务器，验证真实解码前后尺寸一致、没有图片 AnimatedOpacity，另覆盖慢详情、插图、菜单、重新分页和页面返回。
- 日志目录 `build/novella-motion`；最终交付目录 `artifacts/0.0.19-dev.2/final`，仅使用新目录，不与旧包混放。
- 构建编号 21，ARM64 versionCode 2021、x86_64 versionCode 4021。沿用包名与签名，可覆盖安装。
- 使用 `tools/test_android_motion.ps1` 的显式 install -r + attach-only 流程，禁止改回会自动卸载的 Flutter drive 安装/结束路径。
- dev.1 的文档、截图及 APK 仅为历史记录，不能再用于证明新版视觉效果。旧版本的不受欢迎动效已从运行代码撤下，历史交付不作批量删除。
- 参考分析和 Luna 复核分别见 `NOVELLA_1.9_MOTION_REFERENCE.md` 与 `MOTION_REPLACEMENT_SCOPE.md`。

## 最终验收记录

- Android 15 x86_64 profile 集成测试通过，日志结束为 `All tests passed` / `Leaving the application running`。firstInstallTime 仍为 `2026-09-11 19:23:03`，本轮未卸载或清空应用数据。
- 双架构 release 构建通过；包名、名称、版本、SHA256、签名、ZIP 完整性、原生库/ZIP 16 KB 对齐通过，Manifest 已无上一版实验性 opt-in。报告 `apk-verification.json` 与 APK 哈希绑定。
- x86_64 release 覆盖安装、冷启动、首页进入搜索再返回首页通过，UI 树保存在 `release-home.xml` / `release-search.xml` / `release-return.xml`。
- 两位 Luna xhigh 的参考分析与最终复核已完成，无新的交付阻断。图片验证包含真实解码与布局/组件断言，未做逐像素首帧比较；未做真机帧率基准，截图不用于宣称流畅度提高。
