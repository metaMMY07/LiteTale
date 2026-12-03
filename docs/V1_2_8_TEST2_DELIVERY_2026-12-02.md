# LiteTale v1.2.8test2（iOS 专用预览构建 b162）交付记录（2026-12-02）

> **`v1.2.8test2`（内部构建号 `162`，仅封装 iOS 未签名设备 IPA，不生成 Android APK）**：在 [v1.2.8test1 (b161)](./V1_2_8_TEST1_DELIVERY_2026-12-02.md) 基础上完整采集共享工作区最新的 iOS 书架栏联动改动——Codex 左侧「全部书源」同款中性玻璃选源组件（[docs/IOS_SHELF_SOURCE_GLASS_2026-12-02.md](./IOS_SHELF_SOURCE_GLASS_2026-12-02.md)）与 Antigravity Gemini Neon 右上 2 <-> 4 图标右锚点连续展开/收缩动画及 `_widthCeiling` 收尾修复（[docs/IOS_SHELF_TOOLBAR_MOTION_2026-12-02.md](./IOS_SHELF_TOOLBAR_MOTION_2026-12-02.md)）。明确不合并、不采集 PR #7（commit `97c507cae7d218cb931ba2dd37f975ecb88b013b`）；已核实隔离快照内无 `lib/services/source_cache_store.dart` 及任何相关导入。

## 1. 版本与隔离构建快照身份（`b162`）

- **交付标识**：`v1.2.8test2`（仅 iOS）
- **iOS Plist 版本**：`CFBundleShortVersionString = 1.2.8`（遵守 Apple 版本号规则）、`CFBundleVersion = 162`、`CFBundleIdentifier = io.github.metammy07.litetale`、`UIDeviceFamily = [1, 2]`、`MinimumOSVersion = 13.0`、`arm64 / iphoneos`
- **源工作区**：`D:/Projects/LiteTale`（分支 `feat/expressive-sources`、`HEAD` 仍为 `7f5cb216a6cb7dce43e4d1ab94787d5c83355321`、真实 `index` 保持空）
- **隔离构建快照（`b162`）**：
  - 隔离目录：`C:/Users/30622/AppData/Local/Temp/litetale-v128test2-b162-snap`
  - Snapshot Commit：`b7350a01f4728d96dab3d70be5ac94a6bf40fa94`（Parent：`7f5cb216a6cb7dce43e4d1ab94787d5c83355321`）
  - Snapshot Tree：`dbb7e5326b0ee0d656a6c5fcc94890cccf36c536`
  - 构建分支：`build/ios-preview-v128test2-b162-20261202`（`b162` 预先核实未占用）
  - 源码采集数：`794` 个文件（`b161` 快照 `c644d93c6e92ecd81d270ff21b82eee65a65392c` 的 `793` 项路径当前共享工作区文件 + 新增 `test/ios_shelf_toolbar_motion_test.dart`）。仅在隔离副本内修改 `pubspec.yaml` 为 `1.2.8+162`、`.github/workflows/ios-preview.yml` 为 `--build-number 162`。
- **相对 `b161` 关键源码差异（9 项）**：
  - 左侧选源与共享几何 + 右侧工具栏连续动画：`lib/widgets/apple_glass_chrome.dart`、`ios/Runner/AppleGlassPlugin.swift`、`lib/pages/home/bookshelf_page.dart`（保留 `AppleGlassSourceGeometry` / `sourceStyle` / `prepareSourceButton`，`AppleGlassActions.animateChanges` 仅书架右上启用、`_widthCeiling` 解耦与单平台视图身份）
  - 测试与文档配置：`test/ios_shelf_menu_test.dart`、`test/ios_shelf_toolbar_motion_test.dart`、`test/ios_solid_surfaces_test.dart`、`AGENTS.md`、`pubspec.yaml`、`.github/workflows/ios-preview.yml`
  - **PR #7 隔离校验**：`lib/services/source_cache_store.dart` 不存在，全库 `.dart` 文件中 `source_cache_store` 导入/引用数为 `0`；既有的 `test5` 玻璃图标、书封 `Hero`、连续原生 `UISlider`、详情局部进度与手风琴、`ReaderMenuMotion`（`mass=1, stiffness=144, damping=21.6`）、原正文翻页及来源隔离均完整保留。

## 2. iOS Preview CI 与最终交付产物

- **GitHub Actions Run ID**：`46798636649`（Run Number：`101`）
- **Run URL**：`https://github.com/metaMMY07/LiteTale/actions/runs/46798636649`
- **环境与结论**：`macos-15`、`Xcode 26.2`（`Build version 17C52`）、`Flutter 3.29.3`、`rustc 1.90.0`，状态 `success`（用时 `12m45s`）；制品 `LiteTale-iOS-preview-101`（Artifact ID `15565642369`，压缩包 `37,893,180` 字节）。
- **最终交付目录**：`E:/Downloads/LiteTale-v1.2.8test2-20261202/`
  - `LiteTale-v1.2.8test2-ios-unsigned.ipa`
    - 大小：`37,887,556` 字节
    - SHA-256：`448188c16ab17e96618591cc4cc278279bfd8ed8c85313c105ceaac54f01bae7`
    - Plist 与结构校验：`CFBundleShortVersionString = 1.2.8`、`CFBundleVersion = 162`、`CFBundleIdentifier = io.github.metammy07.litetale`、`DTPlatformName = iphoneos`、`UIDeviceFamily = [1, 2]`、`MinimumOSVersion = 13.0`、`AssetManifest.bin`、`LXGWNeoZhiSongPlus.ttf`、`rust_lib_wild.framework/rust_lib_wild` 均存在；无 `Payload/Runner.app/_CodeSignature/` 与 `embedded.mobileprovision`（未签名 preview IPA）；ZIP `testzip()` 无错误；与历史对照包 `E:/Downloads/LiteTale-v1.2.8test1-20261202/LiteTale-v1.2.8test1-ios-unsigned.ipa`（`1.2.8 / 161`）Bundle ID 一致，支持同 Apple ID 升级重签。
  - 配套文件：`SHA256SUMS.txt`、`INSTALL.txt`、`ipa-verification.json`、`delivery-receipt.json`、`Podfile.lock`。

## 3. 验证与边界说明

- **整合测试与分析（Codex 最终验收记录）**：`build/qa/ios-shelf-toolbar-20261202/integration-tests.log`（`ios_shelf_menu_test.dart` + `ios_shelf_toolbar_motion_test.dart` + `ios_solid_surfaces_test.dart` 共 `19` 项全过）、`integration-analyze.log`（`5` 文件无问题）。（旧 `ios_glass_navigation_test.dart` 中 `reader controls reverse smoothly over the same paper` 因已定 `ReaderMenuMotion` 时序差异失败，已保留原参数未动。）
- **本机封装侧边界**：Windows 环境未连接 iPhone/iPad 实体设备安装实测（`deviceTested: false`）；虽本次 Xcode `26.2` 已通过全部 Swift 原生源码编译打包，书架左上「全部书源」原生胶囊、右上 `88 <-> 176pt` 连续玻璃展开与模糊退场、详情局部手风琴/进度及连续 `UISlider` 等实际玻璃观感与触控体感仍由用户真机验收。
