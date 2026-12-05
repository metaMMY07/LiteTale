# 第三方来源说明

## LightNovelReader 设置界面

设置的分组、主题与纸张预览、数据操作和统计布局参考 [dmzz-yyhyy/LightNovelReader](https://github.com/dmzz-yyhyy/LightNovelReader) 的 `1.1.0`，固定提交为 `a972c991d5b64db95830d8de77986da8cf456044`，与用户提供的截图对应。参考项目按 Apache License 2.0 发布，许可文本见 [LICENSES/LightNovelReader-Apache-2.0.txt](LICENSES/LightNovelReader-Apache-2.0.txt)。原版权归 LightNovelReader 作者及贡献者。

LiteTale 使用 Flutter 与自己的存储、阅读器、书源和更新接口重新适配；没有将上游的 Kotlin/Room 数据库、`.lnr` 格式、账号、AppCenter 或社区端点迁入。可在 [固定版本源码](https://github.com/dmzz-yyhyy/LightNovelReader/tree/a972c991d5b64db95830d8de77986da8cf456044) 查看对应实现。

## Wild

本项目是 [niuhuan/wild](https://github.com/niuhuan/wild) 的修改版本，保留上游 Git 提交历史。原项目及其贡献者的代码按 GNU General Public License v3.0 发布，完整许可见仓库根目录的 [LICENSE](LICENSE)。

本修改版没有声称拥有 Wild 原始代码或上游贡献者作品的著作权。

## Novella 与轻书架

1.2.0 封面首显的显示记录、预览保留及交叉渐变行为参照 Novella 固定提交 `bedd62c5a20aa80e9bf922b33ea12887d991aa8a` 的 `apps/mobile/src/components/book-cover-image.tsx`，按 LiteTale 的 Flutter ImageStream、实际绘制、书源隔离与缓存独立适配。iOS 的200ms ease-in-out 对照 Expo Image `expo-image@58.0.16` 的 UIKit transition 配置；Expo 版权归650 Industries，MIT许可见 `LICENSES/Expo-MIT.txt`。Novella 原作者与贡献者版权及仓库AGPL-3.0许可保留。未引入其账号或服务端接口。

Windows 应用图标取自 [celia-sh/Novella](https://github.com/celia-sh/Novella) 仓库中的 `apps/mobile/assets/icon.png`。该仓库按 GNU Affero General Public License v3.0 发布，许可文本见 [LICENSES/AGPL-3.0.txt](LICENSES/AGPL-3.0.txt)。

轻书架接入参考了 Novella 的 `archive/flutter` 分支和 LightNovelShelf/Web 公布的接口约定。网络客户端使用 Dart WebSocket 与 HTTP 独立实现；0.0.18 增加原生登录、搜索、目录和阅读适配。登录遵循官方表单的密码 SHA-256 协议。匿名首页仅调用 `GetLatestBookList`，受限接口仍按站点要求登录。

书目、封面与网站内容由 [轻书架](https://www.lightnovel.app/) 提供，接口服务位于 `api.lightnovel.life`。完整书库、搜索、详情与阅读仍遵循轻书架的账号及权限要求；应用不绕过这些限制，也不会将文库8账号传递给轻书架。

内嵌网页的视觉适配参考了 [LightNovelShelf/Web](https://github.com/LightNovelShelf/Web) 公开的组件结构（AGPL-3.0），在本地添加独立样式，不复制其账号、书架或正文业务实现。原站导航、来源标识、账号权限及阅读设置保留不变。

## 字体

本项目打包了 `LXGWNeoZhiSongPlus.ttf`（霞鹜新致宋 Plus）。字体元数据显示：`Copyright (c) 2023-2026 LXGW; Information-technology Promotion Agency, Japan (IPA), 2003-2019.`，并要求使用者接受 IPA Font License v1.0。完整许可见 [LICENSES/IPA.txt](LICENSES/IPA.txt)。

Android 集成测试包含上述字体的少量字符 WOFF2 子集，仅用于验证字体转换，不在常规 APK 入口引用。原始字体和 IPA 许可随源码保留。

轻书架章节字体运行时由书源提供。WOFF2 解码使用 `woofwoof`（MIT）及其 WOFF2/Brotli 依赖；版本固定在 `rust/Cargo.lock`，不是将章节字体作为应用资源分发。

## Material 形状

加载指示器使用 [`material_new_shapes`](https://pub.dev/packages/material_new_shapes) 1.0.0 的 Flutter 多边形与 Morph 几何实现，许可为 MIT；版权归 2025 Agbama Gifted，许可文本见 [LICENSES/material_new_shapes-MIT.txt](LICENSES/material_new_shapes-MIT.txt)。形状顺序参考 AndroidX Material 3 的公开实现，应用中的加载组件由本项目实现。

## 书架图标

iOS 书架使用 [Tabler Icons v3.30.0](https://github.com/tabler/tabler-icons/tree/v3.30.0) 的文件夹、书本、勾选及首页轮廓。版权归 2020–2024 Paweł Kuna，许可文本见 [LICENSES/tabler-icons-MIT.txt](LICENSES/tabler-icons-MIT.txt)。

## 拷贝漫画与连续阅读

漫画源运行时移植自 [VeneraX 固定提交 5fcdb979](https://github.com/Kyosee/VeneraX/tree/5fcdb979b9ea64b4b070687eb2955e84a5343924)：`lib/assets/venera_init.js`、HTML DOM 与转换 API 桥接，按 GPL-3.0 适配；许可见 `LICENSES/Venera-GPL-3.0.txt`。LiteTale 的来源隔离、导入存储和界面接线为本项目实现。QuickJS Flutter 桥接使用 Kyosee/flutter_qjs `8feae95df7fb00455df129ad7a0dfec1d0e8d8e4`（MIT），固定源码及 Android NDK/16KiB 补丁见 `third_party/flutter_qjs/`，保留其与 QuickJS 的许可。

拷贝漫画的公开接口解析及正常 App 请求协议参考 [Kira v1.7.8](https://github.com/caolib/kira/tree/4f7d744349af13817c43fc9ecebe37b4a358af18) 的接口与请求头实现，固定提交 `4f7d744349af13817c43fc9ecebe37b4a358af18`，按 MIT 许可适配；版权归 2026 孤独的Lonely，完整许可见 [LICENSES/Kira-MIT.txt](LICENSES/Kira-MIT.txt)。完整章节请求的版本和公共证书指纹由官方公开 Android 3.1.1 安装包核对，不使用其他应用的账号、Cookie 或私钥。原站要求的登录、验证和限流仍按真实响应处理。

连续滚动的可见页与外部跳页分离、按需加载策略参考 [VeneraX](https://github.com/Kyosee/VeneraX/tree/5fcdb979b9ea64b4b070687eb2955e84a5343924) 与 [Ciallo-Reader](https://github.com/roxycon-dev/Ciallo-Reader) 的公开实现及设备测试。LiteTale 使用现有 Flutter 列表、图片缓存、来源会话和阅读进度独立实现，未复制这两个项目的阅读器源码。

## 听书

在线音色使用 Moosphan 维护的 Flutter Edge TTS，固定提交为 `a06632a85255916ffacb21543a36c77026a2f950`。该库以 MIT 许可发布，其中源自 rany2/edge-tts 的实现按 LGPL-3.0-or-later 使用。依赖源码保留原版权和许可。 [Flutter Edge TTS 许可声明](https://github.com/Moosphan/flutter_edge_tts/blob/a06632a85255916ffacb21543a36c77026a2f950/NOTICE)

## EPUB 参考与依赖

本地 EPUB 的导入和解析为独立 Dart 实现。架构研究参考 [Anx Reader 1.14.0](https://github.com/Anxcye/anx-reader/releases/tag/v1.14.0)（MIT）、[Readium Kotlin Toolkit 3.4.0](https://github.com/readium/kotlin-toolkit/tree/3.4.0)（BSD-3-Clause）、[foliate-js](https://github.com/johnfactotum/foliate-js)（MIT）与 KOReader 的阅读行为（AGPL-3.0）。运行时使用 `xml` 6.5.0（MIT）解析包元数据，以及 `archive` 3.6.1（MIT）的 CRC 工具；依赖许可可在 Flutter 许可证页查看。

1.0.0 使用 `csslib` 1.0.2（BSD-3-Clause，Dart 项目贡献者）解析 CSS 语法树；选择器匹配、层叠、受限样式映射及原生富文本排版由本项目实现。没有移植 Anx 的整个 WebView 阅读器。依赖的完整版权及许可保留在包内，并可通过 Flutter 许可证页查看。

## EPUB CSS 分页引擎（1.0.0+71）

`lib/assets/epub_foliate_paginator.js` 为 [foliate-js](https://github.com/johnfactotum/foliate-js/blob/78914aef4466eb960965702401634c2cb348e9b1/paginator.js) 的原始分页模块，固定提交 `78914aef4466eb960965702401634c2cb348e9b1`。按 MIT 许可使用，完整版权及许可随 APK 保存于 `lib/assets/epub_foliate_LICENSE.txt`。LiteTale 自有适配层负责离线资源、安全清理、混合版式的逐资源分派、位图缓存和阅读界面接线；没有复制 Foliate 的整个应用。本地 EPUB 使用普通翻页。

## PTQBookPageView / PTQFlipper

Android 仿书翻页移植自 [FantasticPornTaiQiang/PTQFlipper](https://github.com/FantasticPornTaiQiang/PTQFlipper) 的 PTQBookPageView，固定源码版本 `e8901310f0653924ee62dfeb9b3f27612d4fe790`。原版权归 2023 MPGA，按 MIT 许可提供；原许可与版本说明随源码保存在 [`android/ptqbookpageview/`](android/ptqbookpageview/)。本项目增加 Flutter 桥接、页面位图缓存，并按用户要求将翻页背面改为无文字的不透明纸张。

## Material 3 Expressive Loading Indicator

The circular indicator in `lib/widgets/kira_loading_indicator.dart` is taken from `material3_expressive_loading_indicator` 0.1.2 (the version used by Kira v1.7.8), copyright 2026 Priyanshu Patra, MIT. It ports the Android Open Source Project Material 3 LoadingIndicator (Apache-2.0). Local changes: circular-only extraction, class names and reduced-motion lifecycle. See `LICENSES/material3-expressive-loading-MIT.txt`.
