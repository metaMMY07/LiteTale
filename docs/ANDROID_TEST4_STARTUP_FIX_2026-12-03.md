# Android test4 启动故障排查与修复（2026-12-03）

## 已复现的故障

用户报告 Android test4 无法打开，test1 正常。Codex 在 Android API 35 x86_64 模拟器上保留原应用数据，覆盖安装与 test4 同批构建的 x86_64 Release APK（4165），复现无法进入 Flutter 首页。

启动日志 `build/qa/android-startup-test4-20261203/test4-startup.log`：

```text
ClassNotFoundException: io.flutter.plugins.GeneratedPluginRegistrant
MissingPluginException(No implementation found for method getAll on channel dev.fluttercommunity.plus/package_info)
AppInfo.init -> main
```

`main()` 在 `runApp` 之前等待 `AppInfo.init()`；Android 插件未注册使版本信息调用失败，应用因此不能进入首页。模拟器上该次进程仍存活，不能把此复现称为已捕获 native 闪退。

读取实际交付 ARM64 APK 的 DEX class_def 表确认：test1 包含 `io.flutter.plugins.GeneratedPluginRegistrant` 类定义，test3、test4 均缺失。Flutter 引擎内仍有用于反射的同名字符串，单纯搜索字符串会误判。test4 隔离构建目录起初也没有该 Java 文件。

## 构建流程修复

- `tools/build_android.ps1` 先前在 `pub get` 因桌面 symlink 失败后，仅检查依赖元数据存在便继续 `--no-pub` 构建；这些元数据不能证明 Android 插件注册源码已经生成。现改为只对明确的 symlink 场景重试一次 `pub get`，必须成功且注册类源码存在才能构建。修复过程中在原隔离目录重跑 `pub get` 实际成功并生成注册类。
- `android/app/build.gradle.kts` 新增 `preBuild` 依赖检查；无注册类时立即失败，避免绕过 PowerShell 脚本后仍构建出缺插件 APK。
- `tools/android_plugin_registration.py` 解析 APK 的实际 DEX 类定义；`tools/verify_android_apks.py` 必须确认注册类存在，原签名、版本、ABI、ZIP 与 16KiB 对齐检查继续保留。
- Android 构建脚本在构建后执行上述 APK 验证，验证失败不能报告交付成功。

本轮未更改 Dart 功能、缓存修订、iOS 图标/Swift 或界面布局。源工程保持原分支、HEAD 与真实空暂存区。

## 已完成的负例检查

- 新 DEX 校验接受 test1、拒绝故障 test3/test4。
- 在隔离构建目录临时移开注册类后执行 `:app:verifyFlutterPluginRegistration`，实际因缺少注册类而失败；随后已恢复文件。
- PowerShell 构建脚本语法检查通过。

## 修正版验证与交付

Android 修正版已实际构建并交付，沿用公开版本 `1.2.8test4`，内部编号递增至 `2166`（验证用 x86_64 为 `4166`）。iOS 未重新封装。

- 交付文件：`E:/Downloads/LiteTale-v1.2.8test4-android-fix1-20261203/LiteTale-v1.2.8test4-android-arm64-v8a-fix1.apk`
- APK：`31,042,495` 字节；SHA-256 `70ef18ddb20ee35c83850c0fa3a54f9989b2b59297b40924339aa832e3ae0391`。
- 实读旧 test4 APK 与修正版签名一致：证书 SHA-256 `583079a20081a1bedaf8c1fbdf93e92bf3cc3544e0f7246fef7b1625d9066a02`。包名、版本、双 ABI 检查、ZIP、16KiB zipalign/ELF 对齐及真实 DEX 注册类均通过。
- 在同一 API35 x86_64 模拟器从故障 `4165` 执行 `adb install -r` 升级到 `4166`，`firstInstallTime` 保持，未卸载或清除数据；连续三次强停后通过当前启用的 LauncherBlue 启动，均显示首页与四个底栏入口，日志无注册类缺失、`MissingPluginException` 或未处理启动异常。截图同时显示原自定义字体、选源与图标选择仍保留。自动检查记录见 `build/qa/android-startup-test4-20261203/runtime-receipt.json`；首轮测试脚本的隐式启动 Intent 未解析到别名，改用系统解析出的真实别名后完成三次检查，这是测试调用调整。
- 源快照 `6dafe8fa1625bc2e8449d162a53dc7de4594f831`，tree `b22ea43778f947a2b2f3a43aa0c08ae12ba9a65c`；基于 b165 快照，仅改 Android Gradle、构建/验证工具及隔离版本号，新增 DEX 校验工具，共 1,142 个文件。清单记录实际构建文件 SHA-256 与 Git 规范化后的 SHA-256（旧文件 CRLF/LF 差异单列），无其他内容差异。未推送此修复快照或触发 iOS CI。
- 所有先前验收的 Dart/测试文件和 test2 原生图标基准在原工作区与修复构建中仍匹配；原 HEAD、分支及真实空暂存区保持。

交付目录附 `SHA256SUMS.txt`、`INSTALL.txt`、`android-verification.json`、`emulator-startup-verification.json`、`plugin-dex-regression.json`、`snapshot-manifest.json`、`delivery-receipt.json` 和首页截图。`emulatorTested: true`，`physicalDeviceTested: false`；未验实体 ARM64 手机，不将 x86_64 模拟器检查写成真机测试。

后续 Android 封装必须使用修复后的构建/产物检查，至少确认实际插件注册类与一次真实模拟器启动到首页；只通过静态分析、aapt、签名与对齐检查不足以确认应用可启动。旧 test4 Android `2165` 不应继续作为可用安装包交付。
