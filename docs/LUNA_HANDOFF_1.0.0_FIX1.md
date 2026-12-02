# LiteTale 1.0.0 修复构建69交接

2026-10-19。主工程`D:/Projects/LiteTale`；保持用户要求的1.0.0版本名，build69；没有commit/push/发布。保留`AGENTS.md`的既有修改，未改该文件。源码基线和前一轮1.0.0仍在同一工作区，不要回退字体、音量键、书源会话等既有实现。

先读[整合验收](qa/epub-css-fix-2026-10/INTEGRATION.md)；前一轮REA证据仍见[研究记录](qa/epub-css-volume-2026-10/RESEARCH.md)。此次为源码修复，没有再次用REA分析普通源文件。

用户提供`css_test.epub`。上一轮仅支持常见文字CSS，实际文件中的颜色、引用框、提示卡片与表格缺失。本轮扩展ReaderDocument及共用布局／绘制，保留作者明确强调色和局部背景，用户字体／底色／默认文字仍优先。支持子集和链接仍不可点击等边界必须如实说明。

本地分页用`EpubBookFlow`；其页窗包含相邻章节，不能再按整个页窗调用`ReaderPosition.at`或用全局页索引写章节历史。使用所属`EpubFlowPage.owner.pages`和`localIndex`。`ReaderLoaded.presentationKey`只在重排／页窗重置时更新，追加保持同一key。

`PageCurlView.leafCount`用于识别“物理叶追加填满原先空白右叶”，即使展开页总数未变化也要废弃受影响的一张缓存并重新捕获，不能只观察pageCount。其余位图和原生View保留；纸张背面仍是不透明空白。

本地书schema2的`styleRevision`最终为3。旧纯文字和旧富文本均可读，重新选择同一原EPUB升级；书籍ID、href映射的章节编号、导入时间及进度保留。旧CSS数据不完整时不能声称可无原文件恢复。设备截图曾发现表格行间段距，已用行显式边距修正并补测试。

全量634通过／6可选未执行；最后表格修正相关87通过，其中新增1项，去重635通过。20目标分析及最后3目标分析无问题。实际用户文件只读探测1项通过。`tools/qa_epub_css_fix_android.py`负责实际APK、文件选择器和页面检查；设备最终证据在同名QA目录，最终APK摘要以版本说明为准。

旧1.0.0+68安装包保留在`build/releases/1.0.0/`。修复包输出`build/releases/1.0.0-fix1/`，避免与旧包混淆。包名／签名不变；不卸载或清空应用数据，不导出账号/Cookie，不递归删除文件。
