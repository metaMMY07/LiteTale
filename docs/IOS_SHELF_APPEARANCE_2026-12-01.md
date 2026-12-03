# iOS 书架面板外观与书源导入入口

对应用户三张截图：新建文件夹在深色模式下呈浅背景、书架筛选弹层与系统样式不同，以及移除“粘贴规则”。本轮未改版本或重新封装。

## 修改

- `ios/Runner/AppleReaderPanel.swift`：原生文件夹面板保留 `UISheetPresentationController`、键盘自动聚焦、输入校验、系统圆角与关闭完成后的回调。UIKit controller、SwiftUI colorScheme/preferredColorScheme 采用同一 `dark` 配置；背景先按该 traits 解析，再应用到 hosting view、SwiftUI 根内容与系统呈现视图，避免继承浅色宿主窗口的补色。没有改变原生底栏的隐藏/复位顺序。
- `lib/pages/home/bookshelf_page.dart`、`lib/widgets/apple_glass_chrome.dart`、`ios/Runner/AppleGlassPlugin.swift`：iOS 书架源筛选保留动态强调色实心胶囊，点击使用现有 UIKit `UIMenu`，菜单形状、圆角与当前项勾选交给系统。新增实色菜单选项，普通玻璃菜单默认样式沿用；原生符号保持 regular，箭头为 14pt。选择通过稳定 source name 回调，只更改书架过滤条件，不切换全局书源。无原生宿主时使用锚定的 checked-popup fallback，不再弹出旧的居中单选卡片。Android 筛选不改。
- `lib/settings/rule_source_manager.dart`：移除“粘贴规则”按钮、粘贴入口分支及其多行编辑流程，保留本地文件、链接导入、预览/重复检测与所选书源保存。此入口是双端共享 UI，因此两端均移除；普通输入框的系统粘贴能力没有禁止。

## 最小检查

- `ios_shelf_menu_test.dart`、`rule_import_preview_test.dart`、`ios_platform_controls_test.dart`、`source_website_widgets_test.dart`：29 项通过，包含 UIKit 菜单配置/选择回调/同一实例更新、本地文件首次保存与重复跳过、管理页仅保留本地文件及链接入口。
- 书架强调色胶囊筛选、原生文件夹表单关闭后底栏恢复的定向用例：2 项通过，含窄屏与不同字体缩放配置。
- 6 个相关 Dart 源码/测试文件目标分析无问题，差异空白检查通过。日志在 `build/qa/ui-fontweight-20261130/shelf-appearance-related.log`、`shelf-appearance-smoke.log`、`shelf-appearance-analyze.log`。

Windows 本机没有进行本轮 Swift/Xcode 编译或实体 iOS 验收。Flutter 检查证明菜单通道、布局与业务操作接线，不证明 iOS 26 的系统材质最终像素；深色文件夹面板与原生菜单圆角需重新封装后真机复测。此前 iOS 交互返回与评论验证布局修复仍在共享工作区，均未包含于旧 test4 安装包。
