# 0.1.25：本地 EPUB 与原生阅读器整合

2026-10-18，工程 `D:/Projects/LiteTale`，版本 `0.1.25+67`。本轮未 commit/push/远端发布；保留之前工作区与原 AGENTS.md 改动。最终 APK 在 `build/releases/0.1.25/`，摘要见 [发布记录](releases/0.1.25.md)。

用户明确选择沿用自选字体、横屏双页和仿真翻页。先研究成熟实现，再使用本机 REA 对 Anx Reader 正式 APK 的实际 JS 模块做静态拆解；参见 [研究](qa/epub-local-2026-10/RESEARCH.md) 与 [整合验收](qa/epub-local-2026-10/INTEGRATION.md)。没有引入第二个阅读器或改变在线书源选择。

核心新增：`services/epub/epub_models.dart`、`epub_parser.dart`、`local_epub_library.dart`，`sources/local_epub_source.dart`，`pages/local_epub_library_page.dart`。正文与图片转换成现有 reader 的 text/image marker，图像使用严格的 `epub-asset:` 身份，不能当任意文件路径读取。库初始化目录为应用内部 `local_epub/`；SHA-256 身份、阶段目录原子发布、清单校验、离线读取、有界 TTL/LRU/在途合并必须保留。

`SourceId.localEpub` 只用于本地书、历史和统计，不放入 availableSources。书架各状态都提供本地入口；详情使用既有路由，隐藏在线下载/收藏/评论。Reader 与 HtmlReader 的本地预取不依赖当前在线书源，仍检查书籍代数。删除通过 `removeLocalEpub` 等待 `ReadingProgressQueue.discard` 再删除该书历史，防止旧写入复活；定向 evictBook，不清其他书。

实际 Android 验收发现并修复图片空白：原生 PageCurlView 会在 Image 首帧前截图，再移除 Flutter 页。`ReaderRasterReadiness` 按页/资源 token 等待首帧或错误，`ReaderRasterScope` 包住待截图页，`ReaderRasterImage` 使用现有 Image 生命周期，不重复请求/解码。PNG 异步回读前后检查资源 revision、页面 generation 与控制器身份；页面退出、旋转、换图要释放等待。不要改为固定睡眠，也不要在图片没画出时缓存加载占位。原 PTQ 几何、文字弯曲与空白不透明背面未改写。

回归：全量 552 通过/8 可选跳过；配置本机 Edge/Playwright 后额外两项被跳过的文库8浏览器夹具通过（该两文件共 7 通过），去重合计 554 通过/6 可选联网测试未执行。24 个相关 analyze 目标无问题。公开 Alice EPUB 的真实默认 isolate 导入/全章读取/重开也通过，桌面时间不代表 Android 性能。

最终 x64 APK 覆盖安装，回读 SHA 与交付文件一致，原首次安装时间保留。Android 实测选择器取消、EPUB2/3 中文路径/封面/插图、重复/损坏提示、原文件移走后重启、仿真翻页、离线冷启动、横竖屏锚点、自定义阅读字体、历史与移除重导。截图、checks.json 与 installed-package.json 在 `docs/qa/epub-local-2026-10/android/`。不导出账号 DOM/Cookie；本轮没有重新核验在线受限接口，不宣称书源恢复。

QA 输入由 `tools/generate_epub_qa_fixtures.py` 生成；`qa_local_epub_android.py` 负责基础选择器场景，`qa_epub_reader_android.py` 负责已导入 EPUB2 的断网/旋转/翻页截图，`probe_epub_sample_test.dart` 通过 dart-define 接受真实文件。工具仅操作 emulator-5554，保持应用数据，测试完成须恢复无线设置与原字体/翻页设置。蜂窝 svc 命令异步生效，恢复检查需等待。不要对用户实体设备运行这些 QA 脚本。

原 Wenku8/Shelf 缓存、会话隔离、设备 ID 与加密章节字体规则保持。EPUB 默认普通 Unicode 使用阅读字体。DRM/固定版式/ZIP64/任意 CSS 和脚本不支持；后续如需保真出版物布局应另做明确模式，不可暗中替换现有仿真翻页。ARM64 与 120 Hz 实体性能未验证，IPA 仍按已有 macOS 方案推进。
