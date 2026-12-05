# LiteTale：没有 Mac 时的 IPA 构建与实机测试方案

调研日期：2026-10-24（Asia/Taipei）  
本地工程：D:/Projects/LiteTale  
源码基线：7f5cb216a6cb7dce43e4d1ab94787d5c83355321；pubspec 为 1.0.0+73。工作区已有的 AGENTS.md 修改和历史资料保留。  
用户条件：Windows 电脑，无 macOS；有 iPhone 和 iPad，可自行测试；用户提供的系统版本为 iOS 26.6，尚未分别确认机型、iPadOS 版本和开发者会员状态。

## 结论与推荐路线

可以继续沿用 LiteTale 的 Flutter + Rust 工程制作 IPA，无须自己拥有 Mac。Flutter 官方 iOS 构建仍需要 macOS/Xcode，这部分交给云端 macOS；Windows 负责开发、下载构建产物，以及使用侧载工具签名安装到自己的设备。[Flutter 官方部署文档](https://docs.flutter.dev/deployment/ios)

推荐先完成以下闭环：

Windows 修改源码 → GitHub Actions 标准 macOS runner → iPhoneOS arm64 Release → 无签名 IPA 构建附件 → Windows Sideloadly 签名安装 → 用户在 iPhone / iPad 验收。

“生成无签名 IPA”“签名后可安装”“阅读功能验收通过”分别记录结果。现阶段尚未执行 LiteTale 的 iOS 编译、签名、安装或实机测试。

先按普通 Apple Account 自用侧载设计，不要求先购买开发者会员。以后有多人分发需要，再考虑付费开发者账号及 TestFlight。

## 已核验的项目参考

### 1. Novella：同时参考当前实现与原 Flutter 分支

当前仓库是 [celia-sh/Novella](https://github.com/celia-sh/Novella)。它的 README 明确说明当前主线使用 React Native + Expo，原 Flutter 实现在 archive/flutter 分支。本地以前参考的 Novella 1.9 Flutter 包与当前主线不能混为同一套工程。

**当前主线快照**

- 固定提交：`2c6388e632b308af91c07fd3626325110845cfcf`。
- [README](https://github.com/celia-sh/Novella/blob/2c6388e632b308af91c07fd3626325110845cfcf/README.md)。
- [iOS 工作流](https://github.com/celia-sh/Novella/blob/2c6388e632b308af91c07fd3626325110845cfcf/.github/workflows/build_ios_ipa.yml)。
- 工作流使用 macOS/Xcode，生成 iOS 原生工程，关闭代码签名，编译设备 Release，将 .app 放入 Payload 并上传 unsigned IPA。
- 已读取 [成功运行记录](https://github.com/celia-sh/Novella/actions/runs/39986162780)：状态 success，对应上述提交；存在约 29.8 MB 的未过期构建附件 `novella-unsigned-ipa-main-2c6388e`。这里只核验运行状态和附件元数据，没有下载或安装它。
- 值得采用：编译与签名分离、锁定工具链、版本校验、缓存及构建附件。其 Expo/Node 命令不用于 LiteTale。

**更贴近 LiteTale 的 Flutter 归档**

- 分支：`archive/flutter`；快照：`23934b7e7f86002a448613e27c1f1d1906d6d6ac`。
- [Flutter 归档 iOS 工作流](https://github.com/celia-sh/Novella/blob/23934b7e7f86002a448613e27c1f1d1906d6d6ac/.github/workflows/build_ios_ipa.yml)。
- 使用 macos-15、Xcode 26.2、Flutter 3.44.0、CocoaPods 和 `flutter build ios --release --no-codesign`，打包并上传 IPA；还通过 Git LFS 获取其原生资源。
- 这些是参考项目自己的版本配置，并不表示 LiteTale 可以直接升级到相同版本。LiteTale 的 Rust/CargoKit 构建链必须独立保留和验证。
- 不照搬归档里的批量改写 Pods 签名配置、业务服务 secrets 或构建编号策略；先用构建参数关闭签名，必要时只修正明确受影响的目标。
- 没有核验归档分支在当前云端镜像下重新编译是否成功。

### 2. Anx Reader：Flutter EPUB 应用的两条分发路径

- 仓库：[Anxcye/anx-reader](https://github.com/Anxcye/anx-reader)。
- develop 快照：`0c7fc1ad4551f7dbbeba6a6468f69d830957fa2a`。
- [无签名 iOS 构建](https://github.com/Anxcye/anx-reader/blob/0c7fc1ad4551f7dbbeba6a6468f69d830957fa2a/.github/workflows/build-ios.yaml)：Flutter 设备 Release → Payload → unsigned IPA → 构建附件。
- [App Store Connect 构建](https://github.com/Anxcye/anx-reader/blob/0c7fc1ad4551f7dbbeba6a6468f69d830957fa2a/.github/workflows/build-appstore.yaml)：另一条 Fastlane 签名及上传流程，使用 App Store Connect API key 等独立凭据。
- [v1.14.0 发布页](https://github.com/Anxcye/anx-reader/releases/tag/v1.14.0)实际提供 `Anx-Reader-ios-1.14.0-unsigned.ipa`，约 28.7 MB。未下载或安装。
- 值得采用：自用侧载和正式签名发布分开，避免试包时要求 Apple 发布账号。
- 不照搬其 App Store 构建步骤的 `continue-on-error: true`；LiteTale 的编译、签名、打包失败均应使相应任务失败。

### 3. LiteTale 上游与现有工程

LiteTale 来自 [niuhuan/wild](https://github.com/niuhuan/wild)，本地已保留 iOS 工程与 Rust Pod。现有基础可以继续使用，当前任务不需要改写整个客户端或迁往 React Native。

但“仓库里存在 iOS 工作流”只能证明有构建入口，不能代替当前 LiteTale 的成功编译和实机结果。

## 没有 Mac 时的构建和安装选择

| 路线 | 自己需要 Mac | 账号及费用 | 适合当前情况 |
| --- | --- | --- | --- |
| GitHub macOS 构建 + Windows Sideloadly | 不需要 | 可使用普通 Apple Account；免费签名需要定期刷新 | 首选，先在自己的 iPhone / iPad 测试 |
| GitHub macOS 构建 + Windows AltServer / AltStore Classic | 不需要 | 可使用普通账号；同样受免费签名限制 | 备用，有官方 Windows 安装指引 |
| 云端签名 + TestFlight | 不需要 | Apple Developer Program 通常为 99 美元/会员年或当地币种；需要发布配置 | 后续多人测试、更新分发 |
| Codemagic macOS 构建 + 上述任一安装方式 | 不需要 | 个人计划当前提供每月 500 分钟 macOS M2 免费构建；团队计划不同 | GitHub 构建资源或配置不合适时备用 |

费用与安装限制分开看：

- GitHub **公开仓库的标准托管 runner 计算用量**免费；私有仓库有额度及计费，附件存储另有规则。首次试包建议手动触发、设置超时、仅保留短期附件，避免直接运行现有多平台发布流程。[GitHub runner](https://docs.github.com/en/actions/reference/runners/github-hosted-runners)、[Actions 计费](https://docs.github.com/en/billing/concepts/product-billing/github-actions)
- Apple 免费 Personal Team 的描述为每设备最多 3 个应用、最多 3 台测试设备、描述文件 7 天到期。因此 iPhone 和 iPad 两台设备符合该设备数量限制；仍需按实际账号已有设备和 App ID 占用情况安装。重新签名刷新不应通过卸载应用完成，以保留导入书籍和阅读进度。[Apple 账号说明](https://developer.apple.com/help/account/basics/about-your-developer-account/)
- Sideloadly 官方提供 Windows 版本、免费 Apple ID 侧载与自动刷新；具体在用户本机完成账号登录、信任配对、签名和安装。[Sideloadly](https://sideloadly.io/)
- AltStore Classic 的官方 Windows 安装说明还列出了 iTunes / iCloud、配对和 Wi-Fi 同步步骤。安装前按该工具当时的版本要求操作，不在本轮替换用户的驱动或 Apple 软件。[Windows 安装说明](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows)
- TestFlight 单个构建最多测试 90 天，外部测试有相应的测试审核流程。它不能代替开发者账号和签名配置。[Apple 会员费用](https://developer.apple.com/programs/whats-included/)、[TestFlight 概览](https://developer.apple.com/help/app-store-connect/test-a-beta-version/testflight-overview/)
- Codemagic 的 500 分钟指个人计划，不推断为所有账号都可用。[Codemagic 价格](https://docs.codemagic.io/billing/pricing/)

用户提供的 iOS 26.6 作为首批实机验收版本。Xcode SDK 版本和 App 最低系统版本分别管理，不能因为参考项目使用了更新 SDK，就把 LiteTale 最低系统要求抬到高于用户设备的版本。最终支持版本以锁定依赖、云端编译和真机启动结果为准。

## 本地 iOS 适配审计

### P0：先解决可编译、可启动的基础

| 项目 | 当前源码证据 | 实施要求 |
| --- | --- | --- |
| 应用身份和名称 | ios/Runner/Info.plist:9 仍为 Wild；project.pbxproj:473 附近保留上游 Development Team 和 opensource.wild Bundle ID | 改为 LiteTale 和本项目独立 Bundle ID；移除上游团队配置。普通侧载的账号签名由本机工具处理 |
| Flutter / Xcode | release.yml:132 使用 3.29.3，同时写着 master；当前本机 Flutter 基线为 3.29.3 | 先选择并验证明确的 Flutter/Xcode 组合，不盲目追随 latest 或照搬 Novella 版本；必要升级须与 Android 改动隔离并回归 |
| CocoaPods | Podfile 全局 platform 注释；Xcode target 为 13.0；Podfile.lock 仍为较旧插件集合 | 云端按当前 pubspec.lock 生成插件配置并 pod install，核对实际最低版本及锁文件；不做无范围 pod update |
| Rust / FFI | rust_builder/ios/rust_lib_wild.podspec:26 起包含 CargoKit 脚本，构建 staticlib 并 force_load | 验证 aarch64-apple-ios 的 SQLite、TLS、FRB 链接；保留 Flutter/Rust 两侧桥接版本一致 |
| 硬件架构 | 目标是 iPhone/iPad 设备，而非模拟器 | 交付 iPhoneOS arm64，校验 Mach-O platform；即使都是 arm64，模拟器产物也不能作为设备包安装 |

本轮未运行 Xcode、CocoaPods 或 iOS Rust 交叉编译，所以上述项目是待验证项，不记为已修复。

### P0：EPUB 排版存在明确的 iOS 功能缺口

- `lib/pages/novel/reader_cubit.dart:643` 将最新 EPUB CSS 引擎限制在 Platform.isAndroid。iOS 目前会走旧阅读路径，不能宣称已有 Android 当前的原书 CSS 效果。
- `lib/services/epub/epub_css_reader.dart:24` 依赖 `litetale/epub_pages`；`epub_artwork_renderer.dart:13` 依赖 `litetale/epub_artwork`，且后者在非 Android 直接返回 null。没有在 ios/ 中找到对应原生实现。
- 建议在 iOS 端以 WKWebView 实现等价排版/资源加载能力，继续使用现有 EPUB 内容、样式和阅读位置契约；保留自选字体、原书样式、手机单页、平板横屏双页和本地章节无缝衔接。
- 保留已经确定的产品规则：本地 EPUB 不使用仿真翻页；不能为凑齐 IPA 交付而恢复早期有排版问题的简化效果。
- 如采用分页截图桥接，必须验证页面缓存和相邻页预热，避免每次翻页重新加载完整出版物或生成同一页。WebKit 与 Android WebView 的样式/字体布局差异须用样书确认。

### P1：书源与登录链路要在 WKWebView 上分别验证

- `lib/widgets/wenku_webview.dart` 支持 iOS WebView，但 prepareDocumentContext 当前仅在 Android 启用；iOS 仍保留原有网页导航路径。
- persistSession 中的原生 flushCookies 仅用于 Android。不能把 Android 的 CookieManager 行为当作 iOS 已验证结果；需要测试 WKWebView 会话、退出应用后持久化、验证码、GBK 搜索与正文编码。
- Wenku8 现有按 host 限速、429 冷却、总超时、缓存回退和过期请求丢弃保持。遇到限流不能轮换域名、切换传输或清空登录来重试。
- 首批实机分别测发现、搜索、详情、目录、正文、书架；源站故障与客户端失败分开记录，受限登录能力不以公开页面成功代替验收。

### P1：已有原生功能不能漏接

| 功能 | 现状与验收要求 |
| --- | --- |
| 应用图标及 6 种配色 | LauncherIconService 使用 litetale/launcher_icon；ios/ 没有对应实现或 alternate-icon 配置。补上 iOS 主图标及 UIApplication alternate icons，iPhone/iPad 均测试；使用已校准的同一几何模板，仅变化配色 |
| 在线仿真翻页 | page_curl_view.dart 的 AndroidView / PTQ 仅在 Android 使用；其他平台有 Flutter 折叠绘制备用，并不等于已验证的 Android 动画。需要单独验收，不能宣称效果完全一致 |
| 音量键翻页 | AppDelegate.swift:52 已有 volume_button EventChannel 与 AVAudioSession / MPVolumeView 方案，不是完全没有 iOS 实现。需测开关、后台恢复、上下限、阅读器退出及与音乐播放的相互影响 |
| 文件与字体 | 当前依赖中有 file_selector、path_provider、flutter_secure_storage 等，但旧 Pods 锁文件不完整。测试“文件”App 导入 EPUB/TTF/OTF、复制入沙盒、重启保留、阅读字体与界面字体独立 |
| 轻书架章节字体 | 混淆正文仍使用配套章节字体；Unicode 标题单独处理，不能为启用自选字体而破坏正文 |
| 安全存储 | 验证 Keychain 配置和更新安装后凭据读取；不要依赖重装清数据解决测试问题 |
| iPad 页面 | 横屏双页、分屏/尺寸变化、全宽操作页、滚动边缘命中及安全区；阅读页不增加页数、时间、电量等用户已要求移除的信息 |

## 推荐实施顺序

### 阶段 A：独立的构建验证入口

新增一个仅手动执行的 iOS 验证工作流，先在源码层准备，再由授权的 GitHub 执行生成附件：

1. 独立于现有 release.yml；权限采用 contents: read，不创建 Release、不推送 tag、不上传 App Store。
2. 选定标准 macOS runner、明确的 Xcode 路径和 Flutter/Rust 版本；打印实际版本与 SDK 列表，缺失时明确失败。
3. 按锁文件获取 Dart 依赖、iOS Flutter 引擎、Pods 和 Cargo 依赖；缓存键包含工具链和相关锁文件。
4. 首次以当前基线定位编译问题；若必须更新 Flutter，单独记录原因及 Android 回归影响，不能直接替换全局 SDK。
5. 目标为 `flutter build ios --release --no-codesign` 对应的设备构建。确认 Runner.app、FFI 静态库、资源与插件注册存在后，按 Payload/Runner.app 结构打包。
6. 校验可执行文件平台/架构、Bundle ID、显示名、版本、最低系统和资源完整性，输出工具链清单及 SHA-256；上传短期附件。
7. 编译或打包失败必须使任务失败。打包操作不包含批量删除、清空仓库、清空用户数据或重装环境。

当前 release.yml 具有创建公开 Release、运行多平台构建及历史递归清理命令的行为，不用它来进行首次试包。本轮也没有触发该工作流。

### 阶段 B：iPhone / iPad 最小实机闭环

由用户在 Windows 的 Sideloadly 或 AltServer 中完成签名和安装。普通侧载按系统要求启用开发者模式、信任配对；Apple 登录在侧载工具内完成，云端无签名编译不需要 Apple 账号密码。[Apple 开发者模式说明](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)

先测启动、导航、设置、书源公开页面和“文件”App 导入。此时若 EPUB/图标等适配未完成，试包说明列出限制，不作为功能完整版本交付。

### 阶段 C：补齐阅读体验并验收

| 设备 / 场景 | 首批验收内容 |
| --- | --- |
| iPhone，用户提供 iOS 26.6 | 冷启动、竖屏阅读、点击/滑动、字体切换、音量键与回到前台 |
| iPad，单独记录实际 iPadOS 版本 | 横屏双页、旋转、分屏尺寸变化、菜单、书架与设置全宽操作 |
| EPUB 样书 | css_test、末日第 11 卷、创约第 8 卷、浴缸生活；标题页/插图/居中/原书字体、跨章节连续翻页 |
| 本地体验 | 首次与再次打开耗时、连续翻页卡顿、缓存复用、恢复位置、离线重启 |
| 在线书源 | Wenku8 全链路及 429/超时返回；轻书架字体配对；其他保留书源逐个记录 |
| 更新与签名刷新 | 覆盖安装或续签后书籍、进度、字体、设置和合法登录会话仍可使用；不卸载旧包测试 |

运行记录至少包含源码 SHA、IPA SHA-256、签名方式、实际系统及机型、操作步骤、结果。用户可直接提供现象和截图，不要求提供密码或 Cookie。

阶段 D 才处理付费签名和 TestFlight 分发；它与 APK 发布、Android 签名证书分开维护。

## 本轮交付边界

已完成：Novella 当前与 Flutter 归档的源码/工作流核验、成功构建附件元数据核验、Anx Reader 的两条构建路径、Apple/GitHub/Windows 安装规则核验、本地 iOS 源码适配清单。

本轮仅新增调研文档及其来源索引，未修改应用源码、现有工作流、版本号或签名配置；未编译 IPA、未安装侧载工具、未触发 CI、未创建发布、未进行设备测试。

后续优先按 A → B → C 推进：先建立可复现的云端设备构建，再补齐阅读接口，最后由用户的两台实机验收。没有 Mac 不阻碍该流程。
