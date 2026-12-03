# 1.0.0 build71：本地 EPUB CSS 排版与普通翻页

用户已明确取消本地 EPUB 仿真翻页，今后不能再默认接回 PTQ 或用修改全局开关的方式实现。本地书按 `SourceId.localEpub` 在阅读视图与控制器两处禁止 curl，菜单显示普通翻页说明；在线书源继续使用原有偏好。HTML 滚动本来没有仿真翻页。

主工程 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`，版本 `1.0.0+71`。最终包、摘要及签名见 [交付说明](releases/1.0.0-fix3.md)，实际验证边界见 [验收记录](qa/epub-css-engine-2026-10/INTEGRATION.md)。本轮没有 commit、push 或发布 Release。工作区包含大量早期改动，不要重置。

## 核心实现

- `EpubPublicationBuilder` 保存惰性、安全清理后的原始 XHTML/CSS，解析本地 `@import`、字体与图片 URL，保留变量、样式层叠和 SVG 属性。所有资源由合成离线 origin 提供，章节不执行作者脚本。
- `LocalEpubLibrary` schema3/style8 同时保存规范化原生回退和经摘要校验的 `publication.epub`。老schema1/2仍可读；同原文件再导入沿用摘要、href稳定章节映射与阅读记录。导入、替换、移除和异步读取继续检查代数，不扩大清理范围。
- `epub_foliate_paginator.js` 是 MIT 上游固定提交 `78914aef4466eb960965702401634c2cb348e9b1` 的原始模块。自有 `epub_page_engine.js` 将流式资源交给分页器，固定资源按viewport/viewBox等比缩放。不要写成“Foliate原生支持整本混合版式”；是外层逐资源分派。
- `EpubPageChannel` 最多三个离线 WebView，`EpubCssReader` 串行桥接、合并相同页面读取、最多10张／16MiB页面缓存。只捕获当前／相邻可见页，等待字体、图片及视觉帧；不整书截图。移除过的实验性 `compose`/`pageRasterizer` 路径不要恢复。`offscreenPreRaster=false` 避免长多栏章节耗尽Chromium tile预算。
- `EpubBookFlow` 沿用有界整书页面窗口。CSS路线每次最多新读一个相邻章节，窗口32页；原生回退仍为64页。页面窗口增长不更换书籍／章节身份。
- 进度新增可选 `epubOffset`，原有字符偏移仍保留。真实 DOM 与旧 ruby／图片标记的文本长度不同，不能混用。语义标签使用实际 DOM 文本，图片用“插图”，不朗读内部资源 URL。
- 自选阅读字体使用经校验的私有原件副本；颜真卿字体 `vhea` 错误版本 `0x00010001` 仅在浏览器副本中改为 `0x00011000` 并更新校验和。不得重写原字体或全局字体。固定页不套正文自选字体。

## 验证与后续边界

657项自动测试通过，6项可选联网跳过。离线 Chromium 回放132章节／1158页、8个固定资源，无页面错误或外部资源请求。Android实际APK测试、字体恢复、安装身份和交付摘要见验收记录。

当前CSS内核接入Android分页阅读。连续滚动、其他平台仍是旧原生实现；没有宣称iOS、实体ARM64、120Hz或所有书籍兼容。脚注外观保留但内部链接点击未接入；不运行书内脚本或联网资源，纸张背景纹理尚未与CSS页面合成。缺失或加密字库按原书可用资源回退；没有解密DRM。

后续优先针对用户实际版式反馈和稳定性修复，避免为翻页特效重新牺牲排版。在线账号、Cookie、轻书架设备ID、加密章节配套字体、全宽设置与书源请求链保持原实现。
