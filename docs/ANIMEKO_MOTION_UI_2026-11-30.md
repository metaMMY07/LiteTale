# 2026-11-30 双端转场与 iOS 控件整合

本轮由 Codex 与 Antigravity 的 Gemini Neon（会话 `9615cc14-d5e5-4639-8087-3a7e0d515e59`）共同修改 `D:/Projects/LiteTale`。本轮未封装、未改版本、未提交或推送；上一轮 test2 安装包不包含本次修改。

## 页面动效与保留项

先读 [Animeko 调研](research/ANIMEKO_NAVIGATION_2026-11-30.md)。Codex 使用 REA 检查官方 v6.4.1 APK 并核对固定版本源码，Android/iOS 普通页面统一为 200ms 旧页淡出、400ms 新页短滑淡入，位移为屏宽 1/16。原生挂载保护仍可最多等待 100ms；不能把名义 600ms 时间轴当作所有页面实际耗时保证。

iOS 边缘侧滑仍跟随手指，可以取消或完成；开始手势不会换掉整棵页面树或重建玻璃。减少动态效果关闭程序转场但保留返回手势。阅读页进退时底栏按同样阶段渐隐渐现；手动侧滑时仍按页面几何裁切。Android 原有 Material You、桌面转场、阅读正文翻页、目录/设置的专门路由沿用。

用户明确要求保留封面动画。`BookCoverRoute`、`BookCoverHeroController` 与独立 Hero 图片 overlay 均保留。`book_cover_motion.dart`、`reader_cover_view.dart`、`reader_page_controller.dart` 与 test2 构建提交 `e3eb7fb0f11d2307e6e3d1a569da246244564079` 对比，仅忽略换行后完全相同。

## AGY UI 整合

- iOS 通用非纯文本 `AppButton` 的强调色文字玻璃改为实色主题强调色胶囊与白字/图标。欢迎页“选择书源”、登录、重试等共用这一实现，显式业务样式保留；普通文字操作和原生系统对话框动作沿用。Android 对应普通 Material 控件原本没有此玻璃分支，保留原样。
- iOS 下载详情 `AppChip` 的强调色标签也补为实色胶囊，保留动态主题颜色；自定义语义色仍可覆盖。阅读标记页的书签操作改用既有 `IosAccentPillButton`。普通黑白玻璃工具按钮、底栏与分段导航不因本轮变成实色按钮。
- iOS 首页左上角通过真正 UIKit `UIMenu` 直接选源，和“书源与账号”使用相同菜单生成方法。`UIAction` 勾选当前源，选中通过 `selectSource` 平台回调进入原 `api.selectSource`；没有推入设置页。内置与导入规则源、持久化失败提示、原书源/revision 隔离保留。首页欢迎页中间的“选择书源”仍可进入设置页办理登录。Android 左上角入口沿用原逻辑。
- iOS“书源与账号”和“阅读显示”各自合并为一个 `IosSettingsSection`，复用“外观”页的连续圆角、56pt 行与缩进分隔线。登录、打开原站、管理书源，以及排版/阅读方式/阅读器外观详情入口保留。

## 录屏 1 的显示问题

逐帧确认设置页第二、三行在进场中丢失左侧文字、图标与部分白底，完成后才恢复。第一行原生菜单和后两行 Flutter 卡片原本处于不同绘制分段；遮挡边界与前页原生玻璃随 Cupertino 视差移动的右边界一致。代码层面有原生平台视图、后置的分散卡片及整页动画裁剪重叠的触发条件。

修复同时移除了普通程序转场的整页抗锯齿裁剪，并将三行合并在同一个分组背景下，避免多个后置卡片与原生视图交错。原生视图仍保留挂载和预览/原生层互斥逻辑。平台合成层的具体遮挡机制是录屏与代码推断，当前没有 iOS GPU/runtime 捕获；不能将分析写成已在真机证明 Impeller 内部根因或已验收最终像素。仍需用户复测录屏中的路径，包括交互侧滑。

## 最小针对验证

Codex 最终独立执行的两个互不重叠测试集合，共 115 项通过：

- 65 项：`app_motion_test.dart`、`ios_glass_navigation_test.dart`、`bookshelf_cover_flight_test.dart`、`book_cover_details_test.dart`。
- UI 整合后 50 项：`ios_platform_controls_test.dart`、`discovery_auth_state_test.dart`、`source_website_widgets_test.dart`、`ios_solid_surfaces_test.dart`、`reader_controls_test.dart`。
- 17 个相关 Dart 源码/测试文件最终 `flutter analyze --no-pub` 无问题；没有跑全仓回归。
- AGY 另报最后一次补齐标签后 43 项针对检查通过，包含阅读标记；与上面存在重叠，不累计为新增总数。

日志在 `build/qa/animeko-motion-20261130/root-targeted.log`、`integrated-ui.log`、`integrated-analyze.log`。REA 完整方法证据、录屏逐帧图、AGY 回执与保留文件对照也在同一目录。

本机为 Windows，没有本轮 Xcode 编译或实体 Android/iPhone/iPad 动画与材质验收。原生菜单的实际位置、玻璃合成和帧率由后续装机确认。
