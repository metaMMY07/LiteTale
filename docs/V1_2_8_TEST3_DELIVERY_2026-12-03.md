# LiteTale v1.2.8test3 双端封装交付记录（2026-12-03）

## 摘要

基于 `D:/Projects/LiteTale` 当前完整共享工作区（`feat/expressive-sources` @ `7f5cb216a6cb7dce43e4d1ab94787d5c83355321`，真实暂存区为空），完整采集撤下漫画后的小说最新源码（共 `1,139` 个文件，含小说原站验证闭环、幻梦零后台网络预读恢复、PR #7 小说 RAM/磁盘缓存、`test/source_access/` 与恢复至 `v1.2.8test2` `b7350a01` 的小组件图标基准；严格排除已撤下的 `lib/comics/`、`lib/cubits/comics/`、`lib/pages/comics/`、`lib/widgets/comics/`、`test/comics/`、`LICENSES/Kira-MIT.txt`、`comics-archive/` 与 `build/qa/` 研究证据），在隔离目录与临时 git index 完成 **LiteTale v1.2.8test3（内部 build `164` / Android `2164`）** 双端构建、核验与最终落盘。

- **交付目录**：`E:/Downloads/LiteTale-v1.2.8test3-20261203/`
- **真机与 CF 边界**：`deviceTested: false`、`cfUniqueTriggerConfirmed: false`（未连接真机安装，亦未做真机 Cloudflare 挑战实测）

## 隔离快照与源码一致性

- **源工程状态**（封装前后不变）：
  - 分支：`feat/expressive-sources`
  - HEAD：`7f5cb216a6cb7dce43e4d1ab94787d5c83355321`
  - 真实暂存区：`0` 文件（空）
- **隔离快照**：
  - 提交：`3c358cc41475f60bb95e77f6dc56c85bdd4a7ae5`
  - 树对象：`99be4abac2116ec78b5946bbcc69678f85827dae`
  - 构建分支：`build/ios-preview-v128test3-b164-20261203`（未创建 Tag/Release，未推 `main`）
  - 文件数：`1139`（`1137` 个与源工作区 SHA-256 逐字节一致；仅隔离快照修改 `pubspec.yaml` 为 `1.2.8+164` 与 `.github/workflows/ios-preview.yml` 为 `--build-number 164`）
  - QA 文件哈希核验：`build/qa/novel-source-verification-20261203/final-receipt.json` 中全部 `37` 项 `sha256` 在隔离快照内 100% 匹配
  - 图标基准与零漫画残留核验：`ios/Runner/AppleGlassPlugin.swift` 与 `b7350a01f4728d96dab3d70be5ac94a6bf40fa94` 内容完全一致；快照 `lib/` 扫描 `comic|copymanga|contentmode|kira` 为 `0` 命中；`dart analyze --no-fatal-warnings lib` -> `0` 错误；快照内 `test/ios_glass_navigation_test.dart` 两项图标专项均通过

## Android 产物与核验（arm64-v8a Release APK）

- **文件**：`E:/Downloads/LiteTale-v1.2.8test3-20261203/LiteTale-v1.2.8test3-android-arm64-v8a.apk`
- **大小**：`30,302,243` 字节
- **SHA-256**：`b391f0e2ffe7d872dc32bee36afa781af5aadda8b414707a9a863cfb7d4593da`
- **版本与包名**：`package=io.github.metammy07.novels`、`versionName=1.2.8test3`、`versionCode=2164`、`native-code=arm64-v8a`
- **签名证书**（实测匹配 E 盘历史包 `LiteTale-v1.2.9-android-arm64-v8a.apk`）：
  - `Signer #1 certificate DN: C=US, O=Android, CN=Android Debug`
  - `Signer #1 certificate SHA-256 digest: 583079a20081a1bedaf8c1fbdf93e92bf3cc3544e0f7246fef7b1625d9066a02`
- **格式与对齐**：
  - `tools/verify_android_apks.py --version 1.2.8test3 --build-number 164` 通过
  - `zipalign -c -P 16 4` 返回 `0`
  - 全部 5 个 `arm64-v8a` `.so` ELF `PT_LOAD` `p_align >= 16384`（`libandroidx.graphics.path.so`、`libc++_shared.so`、`librust_lib_wild.so` 为 `16384`；`libapp.so`、`libflutter.so` 为 `65536`）

## iOS 产物与核验（iphoneos arm64 未签名 IPA）

- **CI 工作流**：`iOS Preview IPA` Run `#104`（`47005535339`）
  - URL：`https://github.com/metaMMY07/LiteTale/actions/runs/47005535339`
  - 结果：`success`（Xcode `26.2` build `17C52`，耗时 `6m52s`）
  - CI 产物：`LiteTale-iOS-preview-104`（id `15672851618`，`37,995,112` 字节）
- **文件**：`E:/Downloads/LiteTale-v1.2.8test3-20261203/LiteTale-v1.2.8test3-ios-unsigned.ipa`
- **大小**：`37,989,488` 字节
- **SHA-256**：`26910dcacbfe4ae1517d17bb7978608208db20ea48dff496e37af550da3be307`
- **包内结构与二进制核验**：
  - `zipfile.testzip() == None`
  - `Info.plist`：`CFBundleIdentifier=io.github.metammy07.litetale`、`CFBundleShortVersionString=1.2.8`、`CFBundleVersion=164`（对外交付标签 `v1.2.8test3`）、`DTPlatformName=iphoneos`、`DTSDKName=iphoneos26.2`、`UIDeviceFamily=[1, 2]`、`MinimumOSVersion=13.0`
  - Mach-O `Payload/Runner.app/Runner`：`arm64`（`cffaedfe0c000001`），`1,128,824` 字节
  - 未签名状态确认：无 `Payload/Runner.app/_CodeSignature`，无 `embedded.mobileprovision`
  - 资源与原生桥：`LXGWNeoZhiSongPlus.ttf`、`AssetManifest.bin`、`Frameworks/rust_lib_wild.framework/rust_lib_wild`、`litetale/apple_glass`、`litetale/web_session`、`captureScopedSession`、`AppleReaderPanelChannel`、`AppleThemeReveal` 均存在，包内无 `Kira` 许可资产

## 交付清单（`E:/Downloads/LiteTale-v1.2.8test3-20261203/`）

- `LiteTale-v1.2.8test3-android-arm64-v8a.apk`
- `LiteTale-v1.2.8test3-ios-unsigned.ipa`
- `SHA256SUMS.txt`
- `INSTALL.txt`
- `android-verification.json`
- `ipa-verification.json`
- `delivery-receipt.json`
- `snapshot-manifest.json`
- `Podfile.lock`

## 边界说明

- `deviceTested: false`：未作 Android 或 iOS 真机安装测试。
- `cfUniqueTriggerConfirmed: false`：本机只读探测 HTTP 200 不等于设备端已解决 Cloudflare 触发；真机上的「原站验证」闭环、403/CF 复核及恢复后的 `test2` 图标手感仍由用户真机验收。
