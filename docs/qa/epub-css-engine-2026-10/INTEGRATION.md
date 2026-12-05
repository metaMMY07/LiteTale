# EPUB CSS 排版整合验收：1.0.0+71

日期：2026-10-20。用户本轮明确取消本地 EPUB 仿真翻页，目标改为原书排版、普通翻页和连续阅读。在线书源继续使用原有翻页和会话链路。

## 改动与来源

从“将 CSS 转译为 Flutter 样式子集”改为在 Android 分页阅读中使用原始 XHTML/CSS。`EpubPublicationBuilder` 处理安全清理、本地样式导入和资源映射，`epub_page_engine.js` 接 Foliate 原始分页模块，`EpubPageChannel` 持有最多三个离线章节组件并按需捕获可见页，Flutter负责页面窗口、普通翻页与双页显示。

Foliate 固定提交为 `78914aef4466eb960965702401634c2cb348e9b1`，分页模块未修改，MIT许可随APK打包并可在关于页查看。混合版式由本应用逐资源分派：固定插画按viewport/viewBox等比缩放，流式正文按当前叶面重排。这不是上游整个publication renderer原生支持混合版式的证明，也没有复制其他阅读器完整应用。

每个章节保留实际 DOM 偏移，与旧字符偏移分别记录。字库、图片就绪后才捕获；原始书籍、页面位图、章节组件和异步请求均有限额与生命周期检查。缺失会话只重建一次，过期操作不能覆盖新阅读器。

## 样本与浏览器回放

五本均由用户在本机提供，无书籍上传；解压后的私有QA资源留在 `build/research/epub-css-engine-runtime/`，不作为应用资产分发。

| 样本 | 逻辑章节 | 回放物理页 | 固定资源 |
| --- | ---: | ---: | ---: |
| 创约 某魔法的禁书目录8 | 55 | 358 | 8 |
| 浴缸生活 | 21 | 309 | 0 |
| 末日时在做什么…第8卷 | 21 | 255 | 0 |
| 末日时在做什么…第11卷 | 31 | 230 | 0 |
| css_test.epub | 4 | 6 | 0 |
| 合计 | 132 | 1158 | 8 |

使用 Edge `155.0.4283.62`、精确打包的分页模块及适配层，在640×900视口、488×814内容区回放所有章节。检查资源、字体状态、页面范围、实际首／中间页图像差异及外部网络请求，132章均就绪，无检查错误、无外部请求。页数仅适用于该测试视口，不是应用固定页码，也不表示逐像素对照所有页面。

《浴缸生活》声明的 `title`、`emoji` 字体不在原ZIP内，记录为缺失并使用回退，没有伪称恢复原字库。原书命名字体优先，缺字时补入内置宋体；明确的sans-serif、monospace等栈保持原回退。所提供颜真卿字体有被Chromium拒绝的 `vhea=0x00010001` 标记；生产Dart helper对副本改为 `0x00011000` 并更新校验和后，真实Chromium加载为 `LiteTaleUser`，原文件摘要保持不变。

浏览器详情为 `build/research/epub-css-engine-runtime/browser-report.json`、`font-fallback-report.json`、`user-font-report.json`。只记录元数据和范围；原始HTML与书页图像留在本地QA目录。可重跑工具为 `tools/probe_epub_page_engine.dart`、`tools/probe_epub_page_engine.cjs`、`tools/probe_epub_browser_font.dart`。

## 自动测试与Android实测

- 全量Flutter测试：**657通过／6项可选联网跳过**。真实Chromium离线站点夹具已启用；未把联网书源测试跳过写成API恢复。日志：`build/qa/epub-css-engine/flutter-test-final.log`。
- 定向静态分析12个目标：无问题，日志 `build/qa/epub-css-engine/final-analyze.log`。
- 新测试覆盖原CSS／嵌套导入／字体与SVG资源、安全限制、共享XHTML章节切片、schema3重启与摘要拒绝、惰性截图与合并、原生会话重建、DOM位置独立保存，以及字体版本标记的限定修正。首次定向命令误写一个不存在的测试文件，已由之后成功的全量运行覆盖；没有将该命令列为成功。
- Android环境：API35 x86_64 AVD `novels-materialyou-api35`，WebView `124.0.6367.219`。平板2560×1800，切为竖屏1200×1920后再恢复原视口。使用发布APK覆盖安装，没有卸载／清数据。
- 安装 `versionName=1.0.0`、`versionCode=4071`；`firstInstallTime=2026-09-27 14:47:16`保留。最终安装文件与交付APK摘要一致。
- 五本原书均通过系统文件选择器导入／升级schema3，并在最终APK重开。最后字体回退补丁前的整合包与最终包同为build71，`android/checks.json`保留两阶段记录；带 `installedApkSha256` 的条目对应最终文件，不能把早期条目自动归到最终摘要。
- 实际检查包括：禁书目录固定插画双页、浴缸生活装饰页与正文、两本末日卷的标题页、CSS测试书的标题／首字／强调／引用框／卡片；普通点击与滑动、音量上下反向回到同一画面、本地菜单没有仿书开关、全局curl开启仍普通翻页、横竖屏重排及重开。
- 颜真卿字体通过系统选择器导入“小说阅读字体”，实际正文变为毛笔字形；全局界面字体名称保持原值。测试后阅读字体恢复默认、音量键开关恢复原值，视口恢复2560×1800，在线curl保留原先开启状态。

最终字体回归有一次自动化停在文件选择器的历史目录；工具显式切换Downloads后重跑通过，没有为此修改应用代码。最终恢复状态和安装摘要保存在 `android/qa-final-state.json`。

Android截图与断言在本目录 `android/`，工具为 `tools/qa_epub_engine_android.py`。调用SAF、UI Automator和截图检查的时间包含自动化开销，不是排版／翻页性能基准。前一整合包一次采样PSS约270MiB，只有单点观测，不能据此宣称最终性能、无泄漏或120Hz达标。

## 交付与边界

两ABI的签名、ZIP完整性、ELF机器类型及16KB对齐均通过。最终构建入口 `tools/build_android.ps1`，验证报告 `build/qa/epub-css-engine/apk-verification.json`，交付为 `build/releases/1.0.0-fix3/`；具体摘要见 [发布说明](../../releases/1.0.0-fix3.md)。

CSS内核目前只接入Android分页阅读；滚动阅读和非Android仍沿用旧实现。固定页保持原书字体和尺寸，不套正文自选字号。没有执行书内脚本、联网资源或DRM解密，内部链接／交互式脚注未接入；纸张背景纹理尚未叠加到CSS页面。浅／深色的基础纸张和文字色来自阅读设置，但深色媒体规则、复杂竖排和全EPUB测试集还没有完整验收。

本轮没有实体ARM64、120Hz或iOS设备验收，没有新IPA。源码研究、Chromium回放、模拟器实际APK与实体设备能力分别记录。旧书重新导入同原文件升级，不能删除旧缓存强迫迁移；在线账号、Cookie、轻书架设备ID及加密正文配套字体没有修改或导出。
