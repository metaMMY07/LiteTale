# H1 阅读请求最终整合

2026-10-13，版本 0.1.18。滚动阅读和分页阅读均捕获请求代数、目标书/章及书源会话代数，成功与失败分支拒绝过期请求；关闭后不再发出状态。账号改变时结束加载并提示重新打开章节。

正文与配套字体作为同一 SourceChapter 返回，由 reader state 保存，不再在渲染时读取可被其他请求改写的全局字体映射。已经打开的书仍按自身 ID 解析书源，首页选择不重定向旧书。

正文就绪即可显示，初次加载不等待历史写入；只有已接受的结果可以将不可变快照入队。

- html_reader_requests_test.dart：5 项通过，覆盖旧成功/旧失败晚到、账号变化、关闭中请求、慢存储。
- paginated_reader_requests_test.dart：3 项通过，覆盖分页模式不等待存储、字体配对、账号切换后晚到失败。
- 全量 build/optimization-2026-10/flutter-regression.log：325 项通过、6 项可选联网未启用。

Luna 审查 H1-H3-review.md 中 ReaderCubit catch 漏检会话代数的问题已修复并补回归。其早期 _canonicalJson 临时编译失败不再存在，最终静态分析见 analyze-final.log。设备和视觉结果统一见 INTEGRATION.md。
