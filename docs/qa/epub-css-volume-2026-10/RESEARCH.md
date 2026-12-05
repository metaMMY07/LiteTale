# EPUB CSS：REA 研究与实现取舍

2026-10-19，目标为 LiteTale 1.0.0。用户选择先保留 EPUB 原书样式，继续使用现有自选字体、横屏双页、仿真翻页阅读器，不添加自定义 CSS 编辑器。

## 资料与正式产物

对照 [EPUB 3.3](https://www.w3.org/TR/epub-33/) 的流式 XHTML/CSS 模型，并沿用上一轮研究过的 Anx、Readium、foliate-js。此次不是仅看 GitHub 源码：先阅读本机 `E:/rea/使用说明.md`，使用已部署 REA 检查 [Anx Reader 1.14.0 正式 APK](https://github.com/Anxcye/anx-reader/releases/tag/v1.14.0)，再分析实际打包的 JavaScript。

- APK：`build/research/epub/anx-reader-1.14.0-arm64.apk`，27,520,363 字节，SHA-256 `ac17738ddd11c2b1834494b1a31d494384fcabefa8501c9587ab63fef20b1eb4`。
- 正式包提取目录：`build/research/epub/anx-shipped-js/`；库存清单 `build/research/epub/anx-assets.json`。
- 对照源码固定为 `356b7183e8463e7c60d84a72502d0055e55a19fd`。源码用于定位，行为结论优先来自发布资产。

模块 SHA-256：

| 模块 | 摘要 |
| --- | --- |
| epub.js | `9bd9379153d47663860ea9dbd8e1982727419b60b90ea57fa1bb35389b43d61f` |
| epubcfi.js | `c16f71a2f48f386cb76cfaf0f60eacc19174de6b9e5a30a1988957d394578f27` |
| paginator.js | `4e0cbab16f76c3c3ad3cdec56c13ddbf47857206a5f0a6f934b0f0832f15ac24` |
| book.js | `4142c57c7a58133c7e3313f70223a68c7ca51e3fda3811d3b9a34f265c62223e` |

## REA 证据和边界

APK 库存 `inspect_artifact`：2,760 个文件，未报告完整性矛盾；Unicode 大小写碰撞检查存在工具限制。父证据 `ev_263ecdbfd25cf6924b6481ec70c798a508a7d2106f1c7e4a6428faf6e4ed112a`，视图 `ev_c82c8e6aa4e1f91a12e0a7cf7469938395d7b05fef93034c1444335b1ab319ca`。

`analyze_javascript_application` 选择 `src/epub.js`、`src/paginator.js`、`src/book.js`，读取169,064字节、16,211个 AST 节点。父证据 `ev_fd28d3396d1165247406596fc66d4faa17331dc48e145ff2a9e1e817622d3bcc`，视图 `ev_17c061de12d1812254fcb532035f63d34be50c42aeb79a5eedfd9274d2f4be1c`，目录摘要 `d43b474827fa377a408d31462b84546eae91d4059169ee55ff0e5b783dfbbdc7`。

该图只覆盖所选范围；89个条目在范围外，动态行为仍有未知。`paginator.js` 有一次语法解析失败，因此其插入样式和 `setStyles` 行为仅按原始发布字节人工核对，不能称为 AST 调用图已验证。

- `book.js` 视图 `ev_37b56c77ee71e5dca02d9598243b3ac1a7d70aaf057c806ee2d10b1a8de89eed`。
- `epub.js:EPUB` 视图 `ev_2bddf292b44d5831d3027069f152b87b3665ef0a887a42ae736a7c2396e17e8f`。
- `paginator.js` 资产视图 `ev_7fcb4582c13cd835ede0d73826c02bdcc48de22f634b7b18c3a5a96737f5df0c`，解析状态 failed。
- 本地完整导出 `build/research/epub/rea-css-evidence-2026-10-19.json`，10条记录，26,441,338字节。REA 会话已关闭。

## 观察到的链路

发布版 `epub.js` 的 Loader 将 XHTML 的样式表链接、style 和内联样式映射为本地资源；`replaceCSS` 递归处理 CSS 的 URL 与 @import，并用父路径链防循环。章节按需 load/unload。`book.js` 将原书样式选择与用户字体、主题分开处理：原书结构可保留，用户字体规则有覆盖优先级。`paginator.js` 原始资产含前置及后置样式插入与更新路径。

本地受控回放使用 `tools/probe_shipped_epub_css.cjs`，在 Edge 中执行实际发布的 EPUB loader，输入为自编 container/OPF/XHTML/CSS，不运行外部广告或书籍脚本，除 loopback/blob/data 外禁网。测试实际经过 section.load、CSS @import、blob XHTML 和 iframe computedStyle。

[回放结果](shipped-css-replay.json) 通过：居中标题、2em 缩进、粗斜体、下划线及 ID/important 覆盖行内对齐均符合预期；追加用户字体后居中、斜体仍保留。Anx 会归一化绝对字号，换字体后尺寸也变化，不能据此声称所有尺寸恒定。该结果只验证发布模块的受控回放，不是完整 Anx 应用或其 paginator 的运行验收。

## LiteTale 的采用范围

采用“本地资源解析 → 有限层叠 → 结构化段落与行内 run → 原生测量绘制”的分层思路，独立实现 Dart 转换与 TextPainter 排版。没有复制整个外部阅读器，也没有新增另一套 WebView 阅读界面。`csslib` 1.0.2 仅提供语法树。

CSS 在导入时读取一次并受限缓存，转换结果写入私有 JSON 章节。阅读只读取已有文档；分页测量与绘制使用同一个排版器，仿真翻页继续捕获真实页面。用户字体、纸张和颜色优先，不加载书内字体、不联网拉取样式、不执行脚本。

支持常见块级排版及行内强调；复杂浮动、定位、网格、竖排、动态媒体重排、悬挂缩进和完整浏览器 CSS 不在本轮承诺内。实现和设备边界见 [整合记录](INTEGRATION.md)。
