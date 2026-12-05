# iOS 书架选源入口与首页一致（2026-12-02）

本轮仅调整 iOS。书架左上角「全部书源」使用首页同款中性玻璃，取消强调色实心底和尾部下拉箭头，保留原生带选中状态的选源菜单与书架本地筛选逻辑。

- `AppleGlassSourceGeometry` 统一宽度 `min(136, viewportWidth * 0.34)`、高度 44pt、左侧间距 8pt；书架 AppBar leading 槽位也使用此宽度，保持标题居中。
- `AppleGlassMenu.sourceStyle` 为书架显式启用的配置。其他实色胶囊、详情、阅读和 Android 不启用该选项。
- UIKit 的首页 `sourceButton` 与菜单按钮统一调用 `prepareSourceButton`：相同 `books.vertical`、字号、无强调色的原生玻璃配置、44pt 胶囊高度与 22pt 圆角，随系统深浅色更新。不修改 test5 的全局图标配置。
- Flutter 挂载占位和测试 fallback 共用 `_SourceButtonPreview` 的中性胶囊与图文排版；首页真实 UIKit 工具栏和书架菜单仍走原生菜单回调。
- 原生视图更新选中源时保留自身身份。玻璃实际呈现以设备为准，Windows widget/通道检查不视为 UIKit 渲染实测。

与 Neon 右侧工具栏改动共同整合，见 `docs/IOS_SHELF_TOOLBAR_MOTION_2026-12-02.md`。本轮尚未要求修改版本或封装，既有 v1.2.8test1 安装包不包含这些新改动。

## 整合验收

Codex 在 Neon 原生会话 `9615cc14-d5e5-4639-8087-3a7e0d515e59` 本轮完成回执（step 2400）后，对共享最终代码执行检查：

- `flutter test --no-pub test/ios_shelf_menu_test.dart test/ios_shelf_toolbar_motion_test.dart test/ios_solid_surfaces_test.dart --reporter expanded`：**19 项全部通过**。覆盖原生菜单更新、右侧中间宽度/快速反向/320ms 收尾连续性/单一平台视图、真实书架编辑功能及左右控件整合，也包含 Android 保持原有表现的用例。
- 对 `apple_glass_chrome.dart`、`bookshelf_page.dart` 与以上 3 个测试文件执行 `flutter analyze --no-pub`：**5 文件，无问题**。
- 日志位于 `build/qa/ios-shelf-toolbar-20261202/integration-tests.log` 与 `integration-analyze.log`。
- 额外执行未过滤的 `ios_glass_navigation_test.dart`，与菜单套件合计 36 项通过、1 项旧阅读菜单时序断言失败（`reader controls reverse smoothly over the same paper`，实际 y=587.02，旧断言 544..575）。阅读相关生产文件与 test1 相比内容相同（仅两个文件换行符不同）；没有为适配旧断言回退较慢轻回弹参数。
- 原分支 `feat/expressive-sources`、HEAD `7f5cb216a6cb7dce43e4d1ab94787d5c83355321` 和空的真实暂存区保持。未进行 Xcode 编译或真机测试，不把通道模拟当作原生渲染验收。
