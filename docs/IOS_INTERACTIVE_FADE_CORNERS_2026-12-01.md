# iOS 交互返回短滑渐变与圆角补色修复

用户截图 `f79002dcd1b1f8770d08714ca1714fd6.png` 显示阅读页返回途中左侧圆角外仍有矩形补色，且侧滑没有采用此前要求的 Animeko 效果。本轮只修 iOS 交互页面返回，不修改正文翻页或书封面飞行。

## 原因与修复

- `PageSlideFadeTransition.interactiveBack` 原先使用整屏前景位移、1/3 屏背景视差，并强制两页不透明，绕过程序导航的 1/16 短滑渐变。现在沿用 Animeko 固定版本的同一 pop 分段曲线；侧滑时按控制器当前进度直接采样返回时间轴。SDK 拖动直接写 `controller.value`，其动画状态可能仍为 forward，因此不能仅用 `CurvedAnimation` 的状态选择反向曲线。SDK 手势识别、松手完成/取消及其持续交互标志保留，同一页面和原生玻璃子树不换树。
- 补主题背景的 `ColoredBox` 原先位于 `_IosPageArrival` 圆角裁剪之外。现在把圆角放在整个移动表面之外，连同背景、正文一起裁剪；保持现有 iOS 手机/平板前缘圆角几何。普通程序转场仍不加整页抗锯齿裁剪，只有交互返回中启用，不恢复此前平台玻璃与整页裁剪交错的程序入场路径。
- 阅读页返回时底栏同样消费短滑渐变，停用旧整屏覆盖几何遮罩，避免淡入的底栏被一条无关的直线截断。底栏实例、详情入场后收起与阅读全屏策略保留。

修改生产文件：`lib/theme/page_slide_fade.dart`、`lib/theme/ios_page_arrival.dart`、`lib/widgets/ios_app_dock.dart`。

## 验证

- 新增 `test/ios_predictive_motion_test.dart`：实际 SDK 边缘拖动使用短位移且渐隐，取消后同一 element 原位恢复，再次侧滑可完成返回；独立实际绘制像素确认左上、左下角透出底页，既无主题背景填角，也无正文填角。
- 与 `ios_glass_navigation_test.dart`、`app_motion_test.dart`、`bookshelf_cover_flight_test.dart` 一次运行，共 55 项通过，包含底栏、原生控件实例保留、减少动态效果及封面 Hero。
- 4 个修改源码/测试文件目标分析无问题，相关差异空白检查通过。日志在 `build/qa/ui-fontweight-20261130/ios-back-integration.log`、`ios-back-analyze.log`。
- 未运行本轮 iOS 实体或 Xcode；Flutter 像素检查验证了补色层的裁剪，不能据此宣称原生玻璃 GPU 合成与真机帧率已验收。

本轮没有改版本或重新封装，旧 test4 安装包不包含本修复。此前调研文档中“交互返回恢复完整位移”的描述由本轮用户要求覆盖。
