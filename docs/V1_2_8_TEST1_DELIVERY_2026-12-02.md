# LiteTale v1.2.8test1 构建与交付记录（2026-12-02）

> **`v1.2.8test1`（内部构建号 `161`）**：基于 `v1.2.8`（`b160`）保留全部已验收基础行为（`test5` 玻璃图标、`UISlider` 连续拖动、封面 `Hero`、较慢轻回弹 `ReaderMenuMotion`、来源与阅读历史隔离、正文原翻页逻辑），完整集成 Neon 详情页分卷手风琴与局部进度过渡（`detail_progress_motion.dart`、`book_details_view.dart`）及 DSH 按压反馈与 iOS 书架长按传递（`press_feedback.dart`、`book_card_ink.dart`、`ios_solid_surface.dart`、`settings_widgets.dart`、`bookshelf_tile.dart`、`bookshelf_page.dart`）。未改原分支/提交历史/真实暂存区，未建 Tag/Release 或推送 `main`。

## 1. 版本号与源工作区身份（`b161`）

- **Android 对外版本**：`versionName = 1.2.8test1`，`versionCode = 2161`（`arm64-v8a`），包名 `io.github.metammy07.novels`
- **iOS Plist 版本**：`CFBundleShortVersionString = 1.2.8`（遵守 Apple 版本号格式约束），`CFBundleVersion = 161`（打包/交付标识 `v1.2.8test1`），Bundle ID `io.github.metammy07.litetale`
- **源工作区**：`D:/Projects/LiteTale`（分支 `feat/expressive-sources`，`HEAD` 仍为 `7f5cb216a6cb7dce43e4d1ab94787d5c83355321`，真实 Git `index` 保持空）
- **隔离构建快照（`b161`）**：
  - 隔离目录：`C:/Users/30622/AppData/Local/Temp/litetale-v128test1-b161-snap`
  - Snapshot Commit：`c644d93c6e92ecd81d270ff21b82eee65a65392c`（Parent：`7f5cb216a6cb7dce43e4d1ab94787d5c83355321`）
  - Snapshot Tree：`f00fa6e0e3ea4a715d291e61f575586aebf535c7`
  - 构建分支：`build/ios-preview-v128test1-b161-20261202`
  - 源码采集数：`793` 个文件（完整继承 `b160` 快照 `01bd2c7b484f5b9e1e5c3defb7e8ed5b79ea9e01` 的 `790` 项路径当前磁盘版本 + 新增未跟踪源文件 `lib/widgets/detail_progress_motion.dart`、`lib/widgets/press_feedback.dart`、`test/press_feedback_test.dart`）。仅在隔离快照内将 `pubspec.yaml` 设为 `1.2.8+161`、将 `.github/workflows/ios-preview.yml` 的 `--build-number` 固定为 `161`。
- **相对 `b160`（`01bd2c7b484f5b9e1e5c3defb7e8ed5b79ea9e01`）关键源码比对（15 项差异）**：
  - 版本与构建配置：`.github/workflows/ios-preview.yml`、`pubspec.yaml`、`AGENTS.md`
  - Neon 详情动效：`lib/widgets/detail_progress_motion.dart`（新增）、`lib/widgets/book_details_view.dart`、`test/detail_loading_and_reveal_test.dart`
  - DSH 按压反馈：`lib/widgets/press_feedback.dart`（新增）、`lib/widgets/book_card_ink.dart`、`lib/widgets/ios_solid_surface.dart`、`lib/settings/settings_widgets.dart`、`lib/widgets/bookshelf_tile.dart`、`lib/pages/home/bookshelf_page.dart`、`test/press_feedback_test.dart`（新增）、`test/ios_solid_surfaces_test.dart`、`test/app_motion_test.dart`

## 2. 双端构建与 CI 信息（`b161`）

- **Android 本机 Release 构建**：
  - 命令：`tools/build_android.ps1 -Version "1.2.8test1" -BuildNumber 161`（在隔离快照目录内运行）
  - 日志：`C:/Users/30622/.gemini/antigravity/brain/9615cc14-d5e5-4639-8087-3a7e0d515e59/scratch/android-v128test1-b161-build.log`（`EXIT=0`，`assembleRelease 843.0s`）
  - 校验：`python tools/verify_android_apks.py --version 1.2.8test1 --build-number 161` 通过，并在落盘至 E 盘后复检 `aapt`、`zipalign -c -P 16 4` 与 `apksigner` 证书（与 `E:/Downloads/LiteTale-v1.2.8-20261201/LiteTale-v1.2.8-android-arm64-v8a.apk` 实读 SHA-256 一致）。（附带生成的 `x86_64` 包未纳入最终交付。）
- **iOS Preview CI**：
  - GitHub Run ID：`46697192710`（Run Number：`100`）
  - URL：`https://github.com/metaMMY07/LiteTale/actions/runs/46697192710`
  - 运行环境：`macos-15`，`Xcode 26.2`（`Build version 17C52`），`Flutter 3.29.3`，`rustc 1.90.0`
  - 结论：`success`（制品 `LiteTale-iOS-preview-100`，Artifact ID `15514804256`，压缩包 `37,887,034` 字节）

## 3. 最终交付产物（`E:/Downloads/LiteTale-v1.2.8test1-20261202/`）

- `LiteTale-v1.2.8test1-android-arm64-v8a.apk`
  - 大小：`30,947,994` 字节
  - SHA-256：`740e85c50ac420e1318274fd711d8b5f0a7459bc41e37f4bc60139bf85130e66`
  - `versionName`：`1.2.8test1`，`versionCode`：`2161`，包名：`io.github.metammy07.novels`
  - 签名证书 SHA-256：`583079a20081a1bedaf8c1fbdf93e92bf3cc3544e0f7246fef7b1625d9066a02`（匹配 `v1.2.8 b160` 历史包）
  - 校验：ZIP 完整性、`zipalign -c -P 16 4`（16KB 对齐）、`arm64-v8a` ELF `p_align >= 16384`、无 `enableOnBackInvokedCallback` 全部通过。
- `LiteTale-v1.2.8test1-ios-unsigned.ipa`
  - 大小：`37,881,410` 字节
  - SHA-256：`431e95d36b201ce9748a98c30eb28b9f5f70b334afc0964d30b828168ac66475`
  - `CFBundleShortVersionString`：`1.2.8`，`CFBundleVersion`：`161`，`CFBundleIdentifier`：`io.github.metammy07.litetale`
  - 平台与架构：`iphoneos`、`arm64`、`UIDeviceFamily = [1, 2]`、`MinimumOSVersion = 13.0`、包含 `AssetManifest.bin`、`LXGWNeoZhiSongPlus.ttf` 与 `rust_lib_wild.framework/rust_lib_wild`
  - 签名状态：未签名 preview IPA（无 `Payload/Runner.app/_CodeSignature/` 与 `embedded.mobileprovision`），ZIP `testzip()` 通过。
- 配套交付文件：`SHA256SUMS.txt`、`INSTALL.txt`、`android-verification.json`、`ipa-verification.json`、`delivery-receipt.json`、`Podfile.lock`。

## 4. 验证与实体边界

- Codex 合并验收记录（`docs/MOTION_INTEGRATION_1_2_8_TEST1_2026-12-02.md`）：`50` 项针对测试通过（`build/qa/motion-dispatch-20261202/integration-tests.log`）、`11` 项文件 `analyze` 无问题（`build/qa/motion-dispatch-20261202/integration-analyze.log`）。
- 封装侧已完成快照源码比对、双端构建、E 盘落盘后产物版本/签名/ZIP/16KB 对齐复验；Windows 环境**未连接 Android/iOS 实体设备安装或运行测试**（`deviceTested: false`），真机上详情手风琴触感、局部进度过渡、卡片按压微动效、`test5` 玻璃图标与滑杆手感由用户实机验收。
