# LiteTale 1.0.0 交接

2026-10-19。用户指定最终 APK 版本 **1.0.0**，build68；没有 commit、push 或 GitHub release。主工程仍为 `D:/Projects/LiteTale`。`AGENTS.md` 的已有修改保留，本轮未改该文件。

先读 [整合验收](qa/epub-css-volume-2026-10/INTEGRATION.md)、[REA研究](qa/epub-css-volume-2026-10/RESEARCH.md) 和 [版本说明](releases/1.0.0.md)。基线为 `a4003b1`（0.1.25 EPUB 正式交付）。不要把尚未在实体平板安装或 AVD 音频流限制写成实体按键、120Hz验收。

## 用户要求和入口

- 恢复音量键翻页。历史0.1.15仅隐藏 UI，此次用户明确要求恢复这一项；不要恢复其他已删的操作/更新/数据设置。入口“我的 → 显示 → 阅读显示”，普通/滚动阅读菜单也共用偏好。
- 用户选择先保留 EPUB 原书 CSS，不做自定义 CSS 编辑器。沿用原生阅读器、自选字体、横屏双页、仿真翻页；书内字体和颜色不覆盖用户偏好。
- 新书导入自动有样式；旧 schema1 书需再次选择同一原 EPUB 来升级，因为旧转换没有保存 CSS/原 ZIP。保持稳定书籍及章节身份、导入时间和记录。

## 关键实现

- `epub_css.dart` 通过 csslib 有界解析离线 CSS，`epub_parser.dart` 输出 ReaderDocument；不能恢复远程 CSS、脚本或无限 @import。CSS 只在导入转换时处理，不进入手势帧。
- `reader_document.dart` 以 UTF-16 原文加块样式/行内 run 表示。文档正文必须与 SourceChapter.content 一致，目录切分需保留 run；资源必须属于同一本地书。
- `reader_rich_typography.dart` 共用于测量及绘制。TextPainter 必须给 minWidth=maxWidth=扣除左右边距后的可用宽度，否则短行对齐会失效。缩进 placeholder 不算源字符，只有首片段有缩进。`ReaderStyledParagraph` 用同一 painter 实际绘制。
- `reader_rich_paginator.dart` 分页保存 fragments/源字符范围，缓存键包含完整样式。不要只按纯文本复用不同 CSS 排版。
- 本地 store schema2 保存章节 JSON，仍兼容schema1；同文件旧书升级由暂存、短发布屏障、回滚日志完成。按旧 href 维持 stableIndex；旧章节缺失或歧义时拒绝升级，不能静默错位。
- `EpubReaderPositionStore` 保存文字偏移、插图数量及插图页状态，150ms读取预算、64项RAM；和原历史串行保存。删除先 discard 进度再 clear 位置，晚到异步不能复活旧书。
- `ReaderVolumeTurnScope` 仅在前台当前路由且有内容/开启时订阅 EventChannel；弹窗、后台、关闭均取消。Android dispatchKeyEvent 消费配对down/up，重复down不连跳；不能恢复旧的手工 listener 计数。
- 原生 PTQ 几何和不透明空白背面未改。0.1.25 的图片首帧栅格就绪屏障保留，样式页面在真实绘制后被捕获。

## 测试和产物

全量619通过/6可选联网未执行；APK视觉验收修正短行对齐后相关10项通过（新增1项，去重620通过），41个相关 Dart 最终分析和2目标修正分析无问题。REA 对 Anx1.14.0 发布 APK 和实际打包模块检查完成；paginator.js AST失败边界必须保留，受控 EPUB loader 回放不能写成完整 Anx App 运行。

`build/epub-css-volume/` 保留 full-tests、alignment-regression、analyze-final、analyze-alignment、build-final、apk-verification-final 及 Android 操作日志。自编 EPUB 由 `tools/generate_epub_css_fixture.py` 生成，发布模块回放 `tools/probe_shipped_epub_css.cjs`，安装检查 `tools/qa_epub_css_volume_android.py`。

交付：`build/releases/1.0.0/LiteTale-1.0.0-arm64-v8a.apk` 和 `LiteTale-1.0.0-x86_64.apk`；包名/签名不变，具体摘要见版本说明。x64 已保留数据覆盖安装并回读摘要一致，首次安装时间不变。GitHub仍是0.1.25；没有 IPA。
