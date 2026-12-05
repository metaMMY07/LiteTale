# LiteTale iPhone / iPad 侧载测试

本指南用于无签名 iOS 测试包。Windows 可以完成签名安装，不需要本机运行 macOS。

## 在 Windows 安装

1. 从 [Sideloadly 官网](https://sideloadly.io/)安装 Windows 版本，按工具提示准备 Apple 设备连接组件。
2. 使用 USB 连接 iPhone 或 iPad，解锁设备并信任这台电脑。
3. 在 Sideloadly 选择设备，拖入本次提供的 LiteTale unsigned.ipa，以自己的 Apple Account 完成签名安装。
4. 在设备上按系统提示信任开发者；若系统要求，前往“设置 → 隐私与安全性 → 开发者模式”启用并重启确认。
5. 打开 LiteTale。iPhone 与 iPad 分别安装测试即可。

普通 Apple Account 的免费签名约 7 天需要刷新；Sideloadly 支持自动刷新。后续更新沿用同一账号、Bundle ID 和签名身份，使用覆盖安装保留书籍与进度。[Apple 免费账号限制](https://developer.apple.com/help/account/basics/about-your-developer-account/)

## 首批测试顺序

1. **启动和导航**：冷启动、四个底部入口、深浅色切换、关闭后再次打开。
2. **图标**：在“我的 → 显示 → 主题与纸张”选择六种配色，检查 iPhone/iPad 桌面图标均完整显示。
3. **在线阅读**：先打开 Wenku8 公开推荐书，依次测试详情、目录、正文、点击和滑动翻页；其他源分别测试。
4. **字体**：从“文件”导入 TTF/OTF，分别切换界面字体和阅读字体，再重启确认保留。
5. **本地书**：从“文件”导入较小 EPUB，检查书架、打开、连续翻页及恢复位置。
6. **iPad**：横屏双页、旋转、分屏尺寸变化、设置页面整行点击和滚动。
7. **音量键**：启用阅读器内的音量键翻页后检查方向、退出阅读后的行为，以及与播放音乐共存。

遇到问题时提供设备型号、实际 iOS/iPadOS 版本、操作步骤、截图和该包的 iOS build 编号即可。

## 本次测试包的已知范围

- iOS 本地 EPUB 暂时使用旧 rich-text 排版；Android 当前的原书 CSS/Foliate 原生引擎尚未移植。
- 在线仿真翻页暂用 Flutter 备用实现，与 Android PTQ 的效果一致性尚未验收。
- 编译与结构校验结果见交付记录；以上功能仍需真机验收。包内 ipa-verification.json 记录源码、工具链和明确限制。

完整原书 CSS 排版应在后续 iOS 阅读引擎适配完成后，再用此前提供的样书验收。
