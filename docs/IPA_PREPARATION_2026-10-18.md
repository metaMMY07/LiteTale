# IPA 构建准备

当前任务先完成文库8响应优化。以下是随后制作 IPA 的源码检查结果和执行顺序；尚未编译、签名或发布 iOS 安装包。

## 已有基础

- `ios/Runner.xcworkspace`、Runner Swift 代码及 CocoaPods 配置均存在。
- `rust_builder/ios/rust_lib_wild.podspec` 已接入 CargoKit，构建 iOS Rust 静态库。
- `.github/workflows/release.yml` 已有 macOS runner 上的 iOS 分支，但产物是 `--no-codesign` 后手工封装的未签名 IPA，不能视为已经可直接安装的正式包。该工作流还会发布 release，本次没有触发或修改它。
- 当前执行环境是 Windows；此次 Android 通过不等于 iOS 构建或实机通过。

## 需要先处理的差异

1. **应用标识和签名**：iOS 仍使用旧显示名称 `Wild`、旧 bundle identifier 和原项目签名团队。改为 LiteTale 自己的配置，使用实际获授权的签名身份，不能沿用原项目的团队设置。
2. **翻页**：`page_curl_view.dart` 的 PTQ 原生实现使用 `AndroidView` 和 Android 通道。需要核验 iOS 实际走到的回退效果，再决定接入 iOS 原生卷页或补齐 Flutter 实现，不能把 Android 当前效果直接当成 iOS 已具备。
3. **桌面图标**：`LauncherIconService` 使用 `litetale/launcher_icon`，当前 Swift 入口没有对应处理。需注册 iOS 备用图标并实现切换，或在完成前禁用不支持的入口。
4. **系统能力**：逐项核验文件/字体导入、导出、图片访问、保持亮屏、音量翻页和平台权限；iOS 与 Android 的文件保存接口不完全相同。
5. **账号与书源**：核验 Keychain、WKWebView 会话持久化、文库8 GBK 搜索/目录/正文及本次轻量文档读取的实际行为。保留有限超时和网页回退。
6. **构建基线**：核对 Runner 当前 iOS 13 目标与锁定插件/Flutter/CargoKit 的实际要求，以真实编译诊断确定支持范围。

## 执行顺序

1. 在 macOS/Xcode 环境先构建不签名的 **iPhoneOS arm64** 应用，处理 Swift、Pods、Rust 链接与资源错误；模拟器产物单独构建。
2. 在 iPhone/iPad 上验证：启动、三个主要书源的完整阅读链、字体、横屏双页、卷页、深浅色切换、文件选择和账号重启保持。
3. 根据安装方式配置签名：自行签名测试包与签名分发包分别准备。证书、私钥和描述文件使用本机签名存储或 CI secrets，不写进仓库。
4. 使用经过核验的 export 配置封装 IPA，检查架构、版本、bundle identifier、权限及签名；通过实机安装后再交付。

开始制作时只需再确认可用的 macOS 构建环境以及期望的安装/签名方式；这不会阻塞当前文库8 APK 修复。
