# LiteTale 0.0.19-dev.11 视觉与加载状态交接

工程：`D:\Projects\LiteTale`；分支：`feat/expressive-sources`；版本：`0.0.19-dev.11+30`。工作区保留了前几版未提交的书源、阅读器与转场修改。继续工作前先检查 `git status`，不要重置这些文件。上一版全屏路由保持左右水平覆盖；弹窗、底部菜单、标签切换不在转场范围。封面维持直接显示，没有恢复淡入。

## 本版变化

- `lib/widgets/expressive_loading_indicator.dart` 是统一的全屏加载组件。它沿用 Android Material 3 Expressive `LoadingIndicator` 的 SoftBurst、Cookie9Sided、Pentagon、Pill、Sunny、Cookie4Sided、Oval 七形序列，额外加入用户要求的圆形。八段形状在 48 dp 区域内连续变换和旋转；`RoundedPolygon` 到 `Morph` 的匹配只在初始化时计算，帧更新通过 `CustomPainter(repaint:)` 限定在 `RepaintBoundary` 内。支持系统“减少动画”、语义标签和主题主色。
- 发现页推荐、分类、排行、全部的首次加载居中使用同一组件。分类页原来的顶部横条首次加载已移除；已有内容时的局部加载仍保留局部提示。其他独立页面的首次加载也逐步统一到该组件，小按钮、图片和 WebView 的局部进度不在本次范围。
- 跟随系统壁纸时直接使用 Android 提供的完整动态色板。搜索栏、图片占位、选择标记和部分图标使用 Material 主题色与圆角图标；启动器图标增加 `<monochrome>` 图层，支持 Android 的主题图标着色。手动选色仍保留。
- 形状绘制使用 MIT 许可的 `material_new_shapes: 1.0.0`；许可文本位于 `LICENSES/material_new_shapes-MIT.txt`，声明见 `THIRD_PARTY_NOTICES.md`。

## 验证与交接

- Flutter 组件测试：75 项通过、2 项可选联网测试跳过。新增测试验证形状确实变化、减少动画时保持静止、存在加载语义。
- 本版核心文件静态分析：零问题；`git diff --check` 无空白错误。测试截图 `build/material-loading/shape-circle.png` 与 `shape-morphed.png` 已由主代理目视核验；分类初始加载截图 `category-loading-0.png` 与暗色横屏 `dark-landscape.png` 也已目视核验。
- arm64 与 x86_64 发行包已构建，版本、同一签名、ZIP 完整性、所需架构库和 16 KB 对齐均通过。详情见 `docs/releases/0.0.19-dev.11.md` 与 `build/material-loading/apk-verification.json`。x86_64 包在模拟器原位覆盖安装并正常启动，最终启动截图 `build/material-loading/release-launch.png` 已目视核验。旧 dev.10 包归档在 `build/releases/0.0.19-dev.10/`。
- 模拟器画面可验证布局和转场方向，但模拟器仅支持 60 Hz。目标手机或平板上的 120 Hz 流畅度仍需实机性能检查，不能把帧率设计目标写成已实测 120 fps。

后续 Luna 接手时，优先在目标设备比较推荐与分类首次加载、壁纸动态色、暗色模式、主题启动器图标，并用真机录屏/帧时间检查形状绘制是否影响书单滚动。不要将旧版封面淡入、卡片按压、阅读器翻页或页面缩放动画带回。
