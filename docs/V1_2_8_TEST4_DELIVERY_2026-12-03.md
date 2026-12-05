# LiteTale v1.2.8test4 (b165 / Android 2165) Delivery Receipt

## 1. 交付概要
- 显示版本标签：`v1.2.8test4`
- 内部构建号：iOS `CFBundleVersion = 165`（`CFBundleShortVersionString = 1.2.8`），Android `versionCode = 2165`（`versionName = 1.2.8test4`）
- 交付目录：`E:/Downloads/LiteTale-v1.2.8test4-20261203/`
- 源工作区状态：`D:/Projects/LiteTale` 保持 `feat/expressive-sources` @ `7f5cb216a6cb7dce43e4d1ab94787d5c83355321`，真实暂存区为空；未提交、未合并 PR、未建 Tag / GitHub Release、未推 `main`。
- 实机状态：`deviceTested: false`、`cfUniqueTriggerConfirmed: false`（Windows 无 Xcode 真机联调与真机刷包；真机零闪与现网恢复需实体设备复测）。

## 2. 隔离快照与基准核验
- 隔离工作区：`C:/Users/30622/AppData/Local/Temp/litetale-v128test4-b165-snap`（共 `1,141` 个文件；严格排除 `lib/comics/**`、`lib/cubits/comics/**`、`lib/pages/comics/**`、`lib/widgets/comics/**`、`test/comics/**`、`LICENSES/Kira-MIT.txt`、`comics-archive/**`、`build/**`、`docs/qa/**`、`.playwright-cli/**`、`output/**`）。
- 仅在隔离快照内修改：
  - `pubspec.yaml`：`version: 1.2.5+127` → `1.2.8+165`
  - `.github/workflows/ios-preview.yml`：`--build-number "$GITHUB_RUN_NUMBER"` → `--build-number 165`
- 合入哈希核验：`E:/CodexData/multiagents/tasks/litetale-v128test4-packaging-20261203/integration-receipt.json` 中 14 项已验收修改/文档文件 SHA-256 100% 匹配，含：
  - 缓存详情同步命中与原生交接：`lib/services/source_cache_store.dart`、`lib/sources/source_api.dart`、`lib/pages/novel/novel_info_cubit.dart`、`lib/pages/novel/novel_info_page.dart`、`lib/theme/ios_page_arrival.dart`
  - 历史页去除 iOS 单段书源滑块：`lib/pages/home/history_page.dart`
  - 设置页恢复四源「打开原网站」与首页验证区分：`lib/widgets/source_settings.dart`
  - 对应测试与文档：`test/detail_glass_handoff_test.dart`、`test/ios_solid_surfaces_test.dart`、`test/source_website_widgets_test.dart`、`test/source_cache_store_test.dart`、`docs/TEST3_UI_FOLLOWUP_2026-12-03.md`、`AGENTS.md`
- 图标基准核验：`ios/Runner/AppleGlassPlugin.swift` Git blob 为 `bb4cfbf50643a3bbc596852ecd0401ddfb8aa0ef`（SHA-256 `20f33f5c691f6f44e32b37869a5b7f659bd30020f757fcbaea4f82dfa739afe6`），与 `v1.2.8test2`（`b7350a01f4728d96dab3d70be5ac94a6bf40fa94`）逐字节一致；快照 `lib/` 下零漫画模块引用。
- 快照内构建前检查：
  - `dart analyze --no-fatal-warnings lib`：退出码 `0`
  - `flutter test --no-pub test/ios_solid_surfaces_test.dart test/detail_glass_handoff_test.dart test/source_website_widgets_test.dart test/source_cache_store_test.dart`：`+52: All tests passed!`
- 隔离 Git 快照与 CI：
  - Tree OID：`c76a678a15f830c4f220700cc14cd35a52d1c6f1`
  - Commit OID：`e3a95690931840907cb23cac86da160c203a8be8`（父提交 `7f5cb216a6cb7dce43e4d1ab94787d5c83355321`）
  - 远端分支：`build/ios-preview-v128test4-b165-20261203`
  - `iOS Preview IPA` Run：`47018724979`（`https://github.com/metaMMY07/LiteTale/actions/runs/47018724979`，#105 `success`，`10m58s`，Xcode `26.2` Build `17C52`）

## 3. 最终交付产物校验
- Android Release APK：`E:/Downloads/LiteTale-v1.2.8test4-20261203/LiteTale-v1.2.8test4-android-arm64-v8a.apk`
  - 包名 / 版本：`io.github.metammy07.novels` / `versionName = 1.2.8test4` / `versionCode = 2165`
  - 大小与 SHA-256：`30,305,627` 字节 / `409eebcdefb98d3815b3b5ec1b347b41b1261869c1208af93521a71e541606ad`
  - 签名证书 SHA-256：`583079a20081a1bedaf8c1fbdf93e92bf3cc3544e0f7246fef7b1625d9066a02`（与 `v1.2.8test3-android-arm64-v8a.apk` 逐位一致，支持覆盖升级）
  - `tools/verify_android_apks.py --version 1.2.8test4 --build-number 165`：`arm64-v8a`（`2165`）与 `x86_64`（`4165`）均通过 `aapt`、`apksigner`、`zipalign -c -P 16 4`、`zipfile.testzip()` 与 ELF 16 KiB `PT_LOAD` 对齐。
- iOS 未签名 IPA：`E:/Downloads/LiteTale-v1.2.8test4-20261203/LiteTale-v1.2.8test4-ios-unsigned.ipa`
  - 大小与 SHA-256：`37,995,043` 字节 / `d7d57b25dd4a6aca3d56f57f758d3266ec6866411cc432616ad05b37e76736bb`
  - Bundle / 版本：`io.github.metammy07.litetale` / `CFBundleShortVersionString = 1.2.8` / `CFBundleVersion = 165`
  - 独立 ZIP / Info.plist / Mach-O 校验：`testzip()` 无损坏成员（`151` 项）；`DTPlatformName = iphoneos`、`UIDeviceFamily = [1, 2]`、`Runner` 头部 `0xfeedfacf` / `cputype = 0x100000c`（`arm64`）；无 `Payload/Runner.app/_CodeSignature` 与 `embedded.mobileprovision`；含 `Frameworks/rust_lib_wild.framework/rust_lib_wild`、`LXGWNeoZhiSongPlus.ttf`、`AssetManifest.bin`、`AppleGlassPlugin` 及 AOT 编译后的 UI 符号；零 `comics/` 资源。
- 配套交付文件：`SHA256SUMS.txt`、`INSTALL.txt`、`android-verification.json`、`ipa-verification.json`、`delivery-receipt.json`、`snapshot-manifest.json`、`Podfile.lock`。


## 交付后 Android 启动故障修订

原 Android2165 已确认缺少原生插件注册类，无法正常启动，不应继续作为可用包交付。Android2166修正版及实际模拟器启动回归记录见 [启动修复记录](ANDROID_TEST4_STARTUP_FIX_2026-12-03.md)。旧交付文件与原始哈希保留用于追溯。
