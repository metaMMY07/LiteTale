# LiteTale iOS 首次侧载构建

日期：2026-10-24。用户没有 Mac，拥有 iPhone / iPad，并提供 iOS 26.6 供实机测试。

## 构建隔离

- 源码基线：7f5cb216a6cb7dce43e4d1ab94787d5c83355321，公开版本 1.0.0。
- 专用远端分支：build/ios-preview-2026-10-24；本地工作分支仍为 feat/expressive-sources。
- 使用独立 Git index 形成构建提交，不将用户已有的 AGENTS.md 改动、其他未提交资料或工作区数据放入提交。
- 独立工作流：[iOS Preview IPA](https://github.com/metaMMY07/LiteTale/actions)。专用分支 push 启动首次构建，并保留 workflow_dispatch；不创建 Release 或修改主分支。
- 初始提交：7ef9de52ec57fd9e1267a3950a10f180f2739b56。
- [首次运行](https://github.com/metaMMY07/LiteTale/actions/runs/40067738675)已启动；已完成 Rust/Swift 编译，最终链接失败；WOFF2 的 C++ 依赖需在 iOS Pod 声明 libc++。未生成可交付 IPA。

## 配置

- 标准 macos-15 / Xcode 26.2，Flutter 3.29.3 stable，Rust 1.90.0，iPhoneOS arm64。
- 应用名 LiteTale，Bundle ID 为 io.github.metammy07.litetale；移除上游开发者团队。
- iOS 构建编号由独立工作流运行序号提供，不修改 Android 的 1.0.0+73。
- 六套 iOS AppIcon 从当前已校准 Android 图标资源生成；完整缩放，不裁切；原生图标切换接口已接线。
- 保留当前 iOS 13 最低配置，最终以插件解析和编译结果为准；用户系统验收目标仍为其提供的 26.6。
- Podfile 显式声明平台，锁定 Dart 依赖；CargoKit 的完整环境变量打印已移除。
- UIKit 平台方法在主线程处理；现有音量按键实现保留。

## 产物要求

产物是 unsigned IPA，需要用户在 Windows 中用 Sideloadly 等工具签名安装。云端编译不使用 Apple 账号、证书或密码。

打包器检查 Bundle ID、显示名、iPhone/iPad device family、Mach-O iOS device / arm64、六种图标配置、字体资源、可加载的 Rust bridge 符号和 ZIP 完整性，记录 SHA-256、源码、SDK及工具版本。

构建附件包含 IPA、ipa-verification.json、INSTALL.txt、实际 Podfile.lock，保留 7 天。没有执行批量删除、清理数据、卸载、正式发布或 App Store 上传。

## 已知验收边界

- 本地 EPUB 的 Android CSS/Foliate 原生桥接尚未移植至 iOS，当前仍走旧 rich-text 路径。
- 在线曲面翻页在 iOS 走 Flutter 备用实现，未证明与 Android PTQ 效果一致。
- 文件/字体导入、Keychain、网页登录与验证码、音量键、横屏双页和重启恢复仍需 iPhone/iPad 实测。
- 不将编译成功记为完整功能验收，也不以公开页面成功代替真实账号书架测试。

续签和后续升级应使用同一 Apple Account、Bundle ID 及签名身份，覆盖安装保留本地书籍和阅读进度。

## 第二次构建

- 修复提交：542723a7c248e4adcd07d22ff5d1feebd7404cdf。
- [第二次运行](https://github.com/metaMMY07/LiteTale/actions/runs/40068426287)。
- Rust Pod 声明 c++ 库；CargoKit 支持 CI 的明确版本覆盖及已安装数字版本识别，未设置覆盖时 Android 继续沿用原通道。
- 打包器从主可执行文件和已嵌入框架查找 Rust 桥接符号，不假定 CocoaPods 一定将 Rust 静态链接进 Runner。
- 本地回归 23 项通过；CargoKit 三个变更文件 Dart analyze 无问题；打包器 5 项受控契约夹具通过，另验证 Windows 源码目录不能作为 iOS 原生包打包。这些夹具不代表 iOS 编译或实机验收。

## 最终交付

第二次云端运行成功，Rust / Swift / C++ 链接、设备 Release 构建和打包校验通过。源码提交 542723a7c248e4adcd07d22ff5d1feebd7404cdf；iOS build 2，版本 1.0.0。

本机已下载并复核 build/releases/1.0.0-ios-preview-2/LiteTale-1.0.0-ios-2-unsigned.ipa，36,279,104 字节，SHA-256：410eae5f2c8bb0d49913aabebaeffce4d80dd7445c5383b449dfbb4238e41f4b。ZIP CRC 与主包身份/iPhone+iPad family 再次通过。Rust 桥接位于 Frameworks/rust_lib_wild.framework/rust_lib_wild。

未签名，需由用户侧载工具签名安装；未进行 iPhone/iPad 实机测试。EPUB CSS 与在线 PTQ 的 iOS 限制保留。没有合并主分支、正式发布或上传 App Store。本地工作分支和原 Git index 保持，构建提交仅在专用远端分支。
