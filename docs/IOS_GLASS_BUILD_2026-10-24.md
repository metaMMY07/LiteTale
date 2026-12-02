# LiteTale 1.0.0 测试包：iOS 原生玻璃与双端哔哩修复

最终源码快照：`df5410dc2ae8f0ea2c92d1847433724d0a71d770`，远程分支 `build/ios-preview-2026-10-24`。本机原分支与用户暂存区保持；构建使用独立 Git index 创建快照。

## 安装包

- Android arm64：`D:/Projects/LiteTale/build/releases/1.0.0-ios-glass/LiteTale-1.0.0-build74-arm64-v8a.apk`
- Android x86_64：同目录的 `LiteTale-1.0.0-build74-x86_64.apk`，用于模拟器。
- iPhone/iPad：`D:/Projects/LiteTale/build/releases/1.0.0-ios-glass/ios/LiteTale-1.0.0-ios-6-unsigned.ipa`

Android build 74，arm64 versionCode 2074，沿用 build 73 的签名和包名，可覆盖安装。Android 外观保持，包含共用哔哩分页修复；其构建快照为 `04e89a9a73d65ba871797a8d82e9133e27c9f475`。之后的改动均为 iOS 界面和构建记录。

iOS build 6，bundle `io.github.metammy07.litetale`，设备家族 1/2、iPhoneOS arm64。使用 Windows Sideloadly 签名后安装；继续使用之前的 Apple 账号和 Bundle ID，保留应用数据。安装说明和校验清单与 IPA 同目录。

## 已验证

- 最终源码完整 Flutter 回归 **700 项通过**，相关文件静态分析无问题。
- iOS 交互式边缘返回包含拖动、中途取消和完成返回；手机/iPad“我的”页书源入口和全宽布局通过测试。
- 双端共用哔哩章节读取支持超过旧 8 页限制的长章节，保留 64 页安全上限、30 秒预算、同章校验和循环保护。
- [最终 iOS 构建成功](https://github.com/metaMMY07/LiteTale/actions/runs/40078393017)，原生 Swift/Rust 和 Flutter Release 均编译通过。
- IPA ZIP 与 SHA256 校验通过，确认包含原生玻璃工厂、平台视图通道与 `UITabBarController`；SHA256：`e9c4ca2386f890a32fc2561d3dc46a412fb0de6a0f0c802f88e7d066a1bcf68b`。
- 两个 Android APK 的 ZIP、16KB ZIP 对齐和签名校验通过，签名与上一版相同。

## 真机验收

尚未直接操作 iPhone/iPad。请使用新测试包确认原生导航栏的材质与触控、主题切换、横竖屏、返回手势、切换不同书源，以及之前失败的真实哔哩章节。没有获得具体失败书名/章节，长章节验证使用受控测试数据，不能据此保证原站所有章节均可读取。

iOS EPUB 仍沿用之前的富文本阅读器；本次没有迁入 Android 的完整 CSS 引擎。原站验证和广告授权逻辑保持。

REA 实测证据、Novella 当前发行版与 Flutter 归档的区别、GitHub 方案取舍见 [研究记录](IOS_LIQUID_GLASS_REA_2026-10-24.md)。机器校验记录：`docs/qa/ios-glass-2026-10-24/validation.json`；Android 校验记录与 APK 同目录。
