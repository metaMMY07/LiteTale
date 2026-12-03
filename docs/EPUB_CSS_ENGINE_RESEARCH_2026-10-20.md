# EPUB CSS引擎调研与两本新样本定位

2026-10-20。用户要求先研究CSS兼容较完整的成熟项目；本轮完成官方资料、固定源码快照、两本实际EPUB的结构核验及现有导入器复现。没有更换生产阅读器、修改版本或生成新APK。当前安装包仍是1.0.0+70。

**建议以Thorium／Readium的逐资源布局作为主要兼容性参考，以Vivliostyle核对复杂CSS，以Anx的Flutter接线及Readest的排版适配作为实现参考。** 不能仅凭“支持EPUB3”决定直接替换成某个SDK；这两本样本同时涉及混合版式、内嵌字体、注音和浏览器盒模型。

## 1. 两本实际文件的结果

使用本机REA技能和 `E:/rea/使用说明.md` 中的部署核验ZIP库存，随后用独立Python/tinycss2/lxml扫描包结构与CSS，用本项目实际 `parseEpubBook` 复现导入。未执行书内脚本，未修改原文件，未上传到在线阅读器。

| 项目 | 创约 某魔法的禁书目录8 (1).epub | 浴缸生活(1).epub |
| --- | --- | --- |
| SHA-256 | `279a176748fa2f78be14a2165c302f982bc2ff2446165f960a867438b1b8c978` | `4c9555c5cbc7882673e2f6db0ea3531d0b74b2810cb935a37a1213caabbeb8b5` |
| 原ZIP文件数 | 59 | 70 |
| EPUB版本／spine资源数 | 3.0／26 | 3.0／23 |
| 明确固定版式资源 | 8，其余为默认流式 | 0；另有多看全屏／适窗标记 |
| 实际内嵌字体文件 | 7 | 8 |
| CSS文件／声明数 | 5／2517 | 3／791 |
| 实际DOM注音ruby | 175 | 11 |
| SVG元素 | 8 | 0 |
| 当前原生导入复现 | 拒绝整本书 | 成功转换21个逻辑章节，无警告，仅1个特殊页候选 |

### 《禁书目录8》首先是混合版式阻塞

OPF在8个spine itemref上声明 `rendition:layout-pre-paginated`，包括封面、彩插与中途插图；正文资源没有这一标记，使用流式排版。当前 `lib/services/epub/epub_parser.dart:422` 遇任意一个该标记便抛出“这本 EPUB 含有固定版式页面，暂不能用当前文字阅读器打开”。实际纯Dart调用已复现，不是仅由文件名或界面猜测。

因此不能只取消异常：需要逐资源识别版式。插画页按其viewport／SVG viewBox等比例显示，正文继续分页，并处理 `rendition:page-spread-left`／center等单页位置。此书包含7个字库和175处注音，简单转图片或展平文字仍会丢失局部字体及注音位置。

### 《浴缸生活》暴露的是原书结构丢失

原书使用多字体、CSS变量 `--position`、定位、旋转／镜像、阴影、背景图和媒体条件，另有多看的适窗扩展。现有原生段落模型没有完整浏览器DOM／盒模型，`ReaderInlineStyle`也未保存原书字体族。导入没有警告只表示转换成功，不能证明样式保留完整。

当前ruby明确回退成括号中的注释（`epub_parser.dart:1052`附近），原书字体、CSS变量和定位也不会自动因为CSS语法解析成功而被原生绘制器支持。正文／较长设计页不适用3500字以内的特殊页截图路径。

该书23个XHTML引用同一个本地脚本，静态代码用于注释弹窗定位、动画和图片适配。本轮未运行；完整CSS兼容也不等于该脚本交互已支持。应由阅读器实现语义脚注／内部链接，原书脚本不能被当作必须无条件运行的依赖。

库存和OPF声明中的资源路径均存在，CSS扫描未报语法错误；这不保证所有CSS URL实际存在或每条规则都会命中。模板内未用的字体／旋转规则不应当作可见页面缺陷证据。

## 2. 候选项目与取舍

这里分别比较兼容规范、实际阅读器和可嵌入内核。没有统一测试能证明某个项目“支持所有CSS”，最终还取决于浏览器、分页模式和原书写法。

| 项目 | 适合研究什么 | 与当前任务直接相关的边界 | 本轮建议角色 |
| --- | --- | --- | --- |
| [Thorium／Readium Desktop](https://github.com/edrlab/thorium-reader) | 成熟EPUB阅读器的资源加载、分页、字体、注音、固定版式、双页与位置 | 是桌面Electron应用，不能整套搬进Flutter；[3.5.0日志](https://github.com/edrlab/thorium-reader/blob/develop/changelogs/CHANGELOG-v3.5.0.md)明确记录混合流式／FXL改进 | **主要兼容性基线**，优先研究逐资源布局与固定页定位 |
| [Readium Mobile](https://readium.org/architecture/)：[Kotlin](https://github.com/readium/kotlin-toolkit)／[Swift](https://github.com/readium/swift-toolkit) | 原生移动集成、字体偏好、定位和EPUB导航 | 不能把Desktop功能等同两个移动SDK；Kotlin所读Navigator仍按publication整体布局分流；Swift混合资源功能记录在4.0.0-alpha.2，不应直接当作3.8稳定能力 | 移动架构参考；选定稳定版本后独立验证混合页及当前工具链兼容性 |
| [Readium CSS](https://readium.org/css/docs/) | 原书／默认／用户样式的层叠、CJK、字体和分页基础样式 | 是参考样式表，**不是CSS渲染引擎**；直接塞进Dart段落模型不会获得float、ruby或SVG排版；官方说明不适用于固定版式 | 采用其覆盖策略及流式兼容规则；固定版式单独处理 |
| [Readest](https://github.com/readest/readest)／[foliate-js](https://github.com/johnfactotum/foliate-js) | 浏览器保留原书DOM与CSS、按章节加载、字体及多栏分页；Readest增加CJK／竖排适配 | Readest实际用自己的Foliate fork；不能把上游直接当成Readest。Foliate上游明确不支持混合版式，多栏分页也有已知限制，库API无稳定承诺 | 完整HTML/CSS链路与CJK适配参考；混合页需要另行设计，暂不能承诺直接换库即可 |
| [Anx Reader](https://github.com/Anxcye/anx-reader) | Flutter与Foliate/WebView之间的接线、原书样式开关、用户字体及章节位置 | 之前REA分析过正式1.14.0 APK，本项目只借鉴过部分思路，没有移入它的完整DOM分页器；不等于现在拥有其CSS兼容性 | **Flutter落地的重要参考**，关注桥接和生命周期，不移植无关UI／云功能 |
| [Vivliostyle](https://docs.vivliostyle.org/publications/reference-en/en/reference/supported-css-features/index.html) | 专业CSS分页：page floats、分页规则、脚注、CJK、竖排、字体和SVG等 | 本轮候选中值得优先研究复杂CSS排版的项目；支持仍有浏览器与具体属性限制。未测移动性能，也不是现有仿真翻页接口的替代品 | 复杂CSS及出版级排版的参考／对照，不先整套接入主阅读器 |
| [EPUB.js](https://github.com/futurepress/epub.js) | 浏览器EPUB loader、iframe内容、hook与多栏分页的基础实现 | “CSS交给浏览器”仍受分页容器约束；本轮未验证混合书和这两本实际书的页面 | 补充对照，当前没有证据支持其优先于上述主线 |

### 必须保留的细节

- [Readium CSS快速指南](https://readium.org/css/docs/CSS02-quickstart.html)明确前置规范化 → 原书样式（无样式时才使用默认样式）→ 用户配置。不能无条件把每本书的标题和所有元素统一成宋体、统一行高。上轮参照图的标题配置不适合继续作为通用CSS兼容策略。
- [用户设置建议](https://readium.org/css/docs/CSS14-user_settings_recs.html)区分正文偏好和作者明确的局部设计。自定义正文字体仍应保留，但不应默认覆盖SVG、特殊字形、手写信件或装饰标题的字体。具体字体偏好需与用户现有设置兼容。
- [Foliate文档](https://github.com/johnfactotum/foliate-js#the-renderers)明确分为流式和固定版式renderer，不支持两者混合；[多栏分页说明](https://github.com/johnfactotum/foliate-js#the-paginator)也列出限制。只替换成Foliate不能证明解决《禁书目录8》。
- [Swift变更记录](https://github.com/readium/swift-toolkit/blob/develop/CHANGELOG.md)中混合页功能处于4.0.0-alpha.2段落。Kotlin当前所读代码按整体publication.layout选择adapter；这只是有限源码观察，本轮没有将其全平台行为证明为支持／不支持。

### 复用范围与许可证事实

实际读取的固定快照中，Readium CSS／Kotlin／Swift及Thorium为BSD-3-Clause，Foliate和当前Anx为MIT，Readest应用与Vivliostyle为AGPLv3，EPUB.js的 `license` 为两条款BSD。Readest应用的许可与Foliate内核不能混为一谈。若后续复制具体模块，按具体文件与依赖附带许可、记录来源；本轮没有复制这些模块到生产包。

## 3. 建议的改造顺序

### 第一阶段：以样本完成兼容性原型

先保存原始XHTML、CSS、局部字库及资源关系，逐spine保留版式与页位；建立一个真正由浏览器排版的EPUB适配原型。重点门槛是《禁书目录8》的8个固定页与18个流式资源能连续导航，以及《浴缸生活》的字体、变量和注音能在分页后保留。

以Thorium／Readium的逐资源调度为主参考，Anx用于Flutter桥接。先核验两种版式之间的位置和视口切换，再决定采用可复用的具体内核；不直接升级到alpha SDK，不仅删除导入拒绝条件。

此阶段不把原有在线小说阅读器一并重写。当前书源会话、配套混淆字体和已有书架保持原链路；本地EPUB独立保存原书资源。旧书没有原ZIP时保留现有可读缓存，重新导入同文件后再升级，不删除旧记录强制迁移。

### 第二阶段：保留用户阅读能力

将完整排版的可见页接到现有阅读壳：自定义正文字体、主题、横屏双页、目录、音量键、连续跨章、旋转锚点与仿真翻页。固定插画页用缩放，流式正文用重排，两者不能套同一正文行距规则。

仿真翻页只捕获当前／相邻可见页，使用有界缓存，等待字体、图片和真实视觉帧；不得整本书先转成PNG。Flutter的RepaintBoundary不能被默认视为可以捕获平台WebView，需验证Android原生捕获及未来WKWebView快照，接入前保留现有翻页回退。

书籍与章节ID继续沿用当前摘要／href映射。新DOM位置／CFI需独立版本化，并验证与旧章节内字符偏移的转换；旧ruby括号回退与真实DOM文本长度并不相同，不能直接拿旧偏移当新CFI。旧进度先保留，验证成功后再写新格式。

### 第三阶段：回归门槛

将这两本、此前第8／11卷、`css_test.epub`及公开EPUB测试样本组成测试集。至少覆盖：

1. 原书字库按实际元素生效，缺失字体有可读回退；用户更换正文字体后装饰标题和特殊符号仍完整。
2. ruby位于原文字上方／侧方；SVG和固定页等比例显示，左右／居中页位正确。
3. CSS层叠、变量、媒体条件、伪元素、定位与相对字号在分页后仍生效；不把文件含某条规则当作该规则已经正确绘制。
4. 手机竖屏和平板横屏跨章正反翻页、连续点击／手势／音量键、旋转与冷重启位置正确，没有必须手点“下一章”的本地边界。
5. 浅／深色与原书配色、自定义字体、图片延迟、页面缓存失效、离线重开和内存上限分别验证。
6. Android实测与未来iOS WebKit分开记录；桌面截图、官方功能表和模拟器通过均不能替代实体平板验收。

这三阶段是后续实现方案，本轮没有把未实现项目标为通过。

## 4. 证据与可复用文件

- [结构及当前解析结果](qa/epub-css-engines-2026-10/findings.json)：两本书摘要、版式、字库／注音计数、实际解析结果、9个官方仓库固定版本及来源摘要。
- `tools/audit_epub_css_research.py`：只读ZIP/OPF/CSS扫描，无小说正文输出；tinycss2扫描所有CSS及内联样式，未计算选择器是否命中。
- `tools/probe_epub_css_research.dart`：运行现有生产解析器，拒绝也按样本记录后继续下一本；新工具已Dart格式化，结果在 `build/research/epub-css-engines-2026-10/native-parser-audit.json`。
- `tools/fetch_epub_engine_references.py`：只读Git HEAD与固定SHA raw文件，源内容只保存研究目录，不执行第三方构建命令。GitHub公共API本网络配额403，改用 `git ls-remote --symref`；未改凭据、网络代理、REA安装或应用配置。
- 本轮REA完整返回保存在 `build/research/epub-css-engines-2026-10/rea-books.json`。禁书目录父证据 `ev_f09d5b1a535ab5789eedd1776f91b663bc6ccbbb3144d0bdc9fc75c3861ceeca`，浴缸生活父证据 `ev_350b194c0da977038f8532f9d225819167dbd308c44e772d5fbf82445737ca3e`。REA只证明中央目录库存，不证明CSS布局或应用运行结果；其节点数包含根载体，与ZIP成员数不同。
- 旧Anx 1.14.0正式包REA及受控模块回放证据见 [上一轮研究](qa/epub-css-volume-2026-10/RESEARCH.md)。旧受控夹具不等于本轮两本新书在Anx、Readest或Thorium应用中的端到端实测。

固定源码身份（研究时HEAD快照，**不是推荐上线的稳定版本**）：

| 仓库 | SHA |
| --- | --- |
| readium/css | `c62f1ede535c25550d20b3ccd0ac77b123287312` |
| readium/kotlin-toolkit | `89b96c20c447d0aec17db57a06456b7decffde4c` |
| readium/swift-toolkit | `02c488f0a98694ed01d14b6225d0c077f76f15d3` |
| edrlab/thorium-reader | `ba34a587349f96fc959cec5361a3b2d16583ddf7` |
| johnfactotum/foliate-js | `78914aef4466eb960965702401634c2cb348e9b1` |
| readest/readest | `44a3ea12b0e6ba7ec212a2ce1950de987bfaa7d2` |
| Anxcye/anx-reader | `0c7fc1ad4551f7dbbeba6a6468f69d830957fa2a` |
| vivliostyle/vivliostyle.js | `8b0f45382a5aab1c6b298c5632f3e91f7090e72d` |
| futurepress/epub.js | `eee359d0790002115a1156a9833c54f4bcd44c1d` |

尚未完成：替代引擎实际渲染这两本书的逐页对比、混合版式Android集成、内存／首屏／翻页测量、实体ARM64及iOS运行验收。当前结论足以改变后续实现方向，但不足以声称“CSS已完全支持”或发布新的修复APK。
