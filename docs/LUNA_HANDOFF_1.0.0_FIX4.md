# 1.0.0 build72：本地 EPUB 响应优化

工程 `D:/Projects/LiteTale`，分支 `feat/expressive-sources`。本轮承接 [加载性能调研](EPUB_LOADING_PERFORMANCE_RESEARCH_2026-10-20.md)，实现章节资源、字体、版式与页面的有界复用。版本名保持用户要求的 `1.0.0`，build72。最终包及实测边界以 [交付说明](releases/1.0.0-fix4.md)、[整合验收](qa/epub-loading-fix4-2026-10/INTEGRATION.md) 为准。没有 commit、push 或发布 GitHub Release；原工作区的大量修改保留。

## 实现

- `epub_parser.dart` 的整书摘要改为真正用到时才计算。章节 CSS 投影不再附带一次无用的全 ZIP SHA；`LocalEpubLibrary` 首次读取受管原 ZIP 的摘要、解压 CRC、路径和资源上限检查仍保留。
- `LocalEpubLibrary` 缓存成功的章节 HTML／资源投影，按书籍、revision、章节隔离；6项／24MiB／10分钟。原始归档缓存仍是1项／128MiB／10分钟。导入、移除与重新初始化时失效，异步完成及命中后都检查 revision。
- `FontSettingsCubit` 对已验证的阅读字体浏览器副本合并并发加载，1项／64MiB／10分钟。换阅读字体、恢复默认、初始化及关闭时失效；不改变原字体、全局字体或在线混淆配套字体。
- `EpubCssReader` 跨阅读路由共享小型排版元数据与页面，缓存键覆盖 library 实例、书／章、revision、实际字体摘要及全部排版选项，包括 DPR、粗体和配色。元数据8项／32MiB／10分钟，编码页面10项／16MiB／10分钟。原生 WebView 仍最多3个，不能把两种预算重新合并。
- 关闭原 owner 后，成功的共享准备／捕获仍可给新 owner 复用；旧 owner 自己不能继续读取。删书或重导入后旧 revision 不能返回结果。已解码的 Flutter 页面不用为预热再次生成编码图片。
- 最后一个 CSS 阅读器关闭后保留45秒返回窗口，之后串行清理原生章节组件及共享页面／元数据；新阅读器取消尚未开始的清理。不是持久化页面缓存，进程被杀后仍需重新排版。
- `EpubBookFlow` 的 CSS 首次打开优先完成当前可见跨页。为补足右叶可以读取下一章，保留既有前缀奇偶和 DOM 锚点；其余前向窗口延后预取。预取边界从当前可见右叶计算，反复 warm 不会沿着窗口尾部爬完整本书。
- `ReaderSystemUiScope` 提供沉浸布局就绪信号；首次 CSS 分页等待系统栏请求及下一帧，避免缓存命中时按上一条路由的瞬态 inset 误排。双页严格预热从实际左叶开始。
- Android 共享只读分页脚本与默认宋体字节，准备轮询在 ready 前只读状态。Android 11+ 使用 `WEBP_LOSSLESS` 的最快编码模式，旧系统保留 PNG；不降低图像质量或分页分辨率。Dart 同时接纳有界的 PNG／WebP 页面，再由 Flutter codec 解码。

## 测试与诊断

全量 Flutter 测试673项通过，6项可选联网跳过，13个目标静态分析无问题。新增覆盖共享请求原 owner 提前关闭、缓存复用与失效、删书重导入、字体摘要隔离、可见跨页、有限预取、系统布局就绪，以及无损 WebP 解码与无效容器拒绝。

`tools/qa_epub_loading_android.py` 仅操作明确选定的 x64 QA 模拟器，并按当前 APK 摘要标记结果。默认检查五本用户 EPUB 的冷进程打开／热重开、可见锚点、原生池上限及空闲释放；`--regression` 检查普通翻页、音量键、旋转及字体恢复；`--encoding` 对同一原生位图作解码像素一致性和 PNG 编码对照。测试不得卸载／清空应用，临时字体、音量设置、视口和诊断属性须恢复。

日志仅在 `log.tag.LiteTaleEpub=DEBUG` 时记录桥耗时、池数量与几何参数。额外 `log.tag.LiteTaleEpubPixels=DEBUG` 才启用昂贵的解码及 PNG 对照；生产默认没有该额外工作。日志没有书籍正文、账号或 Cookie。编码对照时间不计入所记录的正常 encodeMs。

## 后续约束

本轮没有替换 Foliate 分页模块，也没有改写书籍 CSS。复杂长章首次进入仍需浏览器排版及完整 DOM 页范围枚举；不能称为所有书籍首开瞬时完成。整合报告区分桌面投影计时、Android 原生 RPC 和真实首帧，未测的中位数／P95不得编造。

本地 EPUB 按 `SourceId.localEpub` 固定普通翻页，在线曲面翻页及全局偏好保留。不要恢复页码／电量／时间显示。当前 CSS 路线仅是 Android 分页阅读，未验收 iOS、实体 ARM64 或120Hz。其他已知 CSS／脚注／纸张纹理边界沿用 [build71记录](qa/epub-css-engine-2026-10/INTEGRATION.md)。不调整在线书源、会话、设备ID、登录或 Cookie。本轮也没有删除用户文件或要求重新导入已升级到 schema3/style8 的书籍。
