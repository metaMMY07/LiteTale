# EPUB 响应速度：研究证据索引

2026-10-20。仅研究，不是性能优化版本的验收。

主报告：[EPUB_LOADING_PERFORMANCE_RESEARCH_2026-10-20.md](../../EPUB_LOADING_PERFORMANCE_RESEARCH_2026-10-20.md)。

| 文件 | 内容与边界 |
| --- | --- |
| summary.json | 各用例的中位数、范围、环境、字体／探针摘要；用于主报告表格 |
| parser-report.json | 原生产 Dart 函数的 6 个用例，每例 7 个预热后样本；单独 hash 与准备计时不能相加 |
| browser-report.json | 7 组／35 次浏览器执行，原适配器只加时间戳；包含字体状态和阻断检查，不包含正文 |
| phase-detail-report.json | 每组另做 1 次拆分，定位初次 goTo 与后续字体等待；不能当重复测量统计 |
| artifact.json | 最终 fix3 x86_64 APK 身份及两份实际发布 JS／默认字体摘要；均与工作区一致 |
| rea-anx-summary.json | REA 当前会话的三文件发布资产 AST 摘要、父证据、选择范围和限制 |
| rea-anx-view-module.json | 同一父证据的 View 模块静态视图；不是运行时证据 |
| reference-readers.md | 六款截图阅读器及 Readium／Foliate 的官方来源、固定 SHA 与未知项 |
| probe-parser.dart | 不改生产函数的 Dart 桌面计时探针 |
| probe-browser.cjs | 执行发布 JS 的离线 Chromium 计时探针；--phase-detail 仅增加拆分时间戳 |

样本身份与章节索引由上一轮 `build/research/epub-css-engine-runtime/index.json` 提供，原五本 EPUB 在用户 Downloads。所有章节 HTML／图片和本轮截图只留在私有 build/research，不随本研究文档复制。字体 QA 副本来自上一轮验证，原用户字体未改。

复现实验需在项目根目录执行，沿用现有工具，不要清应用数据或重新安装：

1. 确认最终 APK 的 SHA 与 artifact.json 一致，从它提取列出的两份 JS 到 `build/research/epub-latency-2026-10/shipped/`。默认字体只在与 APK 比较字节一致后读取工作区副本。
2. 缺少已投影的章节时，先使用既有 `tools/probe_epub_page_engine.dart` 处理同样五本书，按原顺序生成上述 index.json；这不是本轮计时的一部分。
3. 将此目录的两个 probe 文件复制到 `build/research/epub-latency-2026-10/`。Dart 显式使用项目 `.dart_tool/package_config.json`，运行 probe-parser.dart，避免重新解析依赖。
4. Node 环境变量 `PLAYWRIGHT_MODULE_PATH` 指向本机已有 playwright，`PLAYWRIGHT_EXECUTABLE_PATH` 指向本机 Edge；运行 probe-browser.cjs，再运行同文件附加 `--phase-detail`。输出在上述私有 research 目录。两个计时实验顺序运行，不互相争用 CPU。
5. 固定正文区、字号、字体、同一浏览器版本和样本 SHA。统计 ready／scan／parser 等同名阶段；不要将自动化脚本总时长、截图落盘或应用启动时间混入首屏指标。

本次机器：AMD Ryzen 9 7845HX，Windows 11，Dart 3.7.2（桌面 JIT），Edge 155.0.4283.62。未清 OS 缓存；Chromium 内部跨 context 复用未排除。Playwright 路由会增加资源交付成本。没有测 Android AOT、WebView 创建、isolate／MethodChannel、原生 PNG 或 Flutter 首帧，因此这些数字不可直接代表用户平板速度。

浏览器各次均 ready、无 pageerror／外网请求。浴缸生活的源书声明 emoji 字体缺失，font-face error 保留在原始记录中并有回退；不将这些记录包装为所有字体完全通过。

本轮没有改生产代码、构建／安装 APK、改账户／书库／偏好、运行参考阅读器完整应用或上传 EPUB。本地不使用仿真翻页的约束保持不变。
