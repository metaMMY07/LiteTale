# 字体问题诊断（0.1.11）

## 结论

截图中的乱码页眉与轻书架章节字体路径一致：正文保留服务端配套 `chapterFont` 才能正确显示，而章节标题来自普通 Unicode 元数据，不能复用正文 family。根代理已在当前工作树将双页标题单独切到阅读设置字体（`ReaderPaperView.titleFontFamily`）；正文仍使用来源 `chapterFont`。

**当前最小正确行为**是保留这个正文/标题分工。一个真实轻书架 WOFF2 与配对 80 字符样本支持“CJK cmap/GID 排序可还原该短样本”的实验假设，但只凭当前一份字体和短样本还不足以安全地把用户字体用于整章或未来随机字体。任何解码都应等源族指纹和多段真实章节覆盖验证后才进入生产；不应直接覆盖 `chapterFont`。

## 源码证据与三源差异

| 书源 | 正文返回的字体字段 | 标题来源 | 对阅读字体的预期 |
|---|---|---|---|
| 文库8 | `Wenku8Source.chapter` 只把 Rust 返回的正文包成 `SourceChapter(content)`，没有 `fontFamily`（`lib/sources/source_api.dart:27-46`）。 | 章节标题来自目录模型（`lib/pages/novel/reader_cubit.dart:52-60`）。 | `chapterFont` 为空时应使用设置里的阅读字体。 |
| 轻书架 | `chapter['Font']` 是章节字体资源路径；代码从 `https://api.lightnovel.life/` 下载，调用 `decodeChapterFont`，用 `FontLoader` 注册，并返回 `SourceChapter(..., fontFamily: family)`（`lib/sources/light_novel_shelf_source.dart:263-303`）。 | 标题单独由 `Book.Chapter[].Title` 填进目录模型（`lib/sources/light_novel_shelf_source.dart:114-125`）。它没有经过章节字体资源或正文解码。 | 正文需继续用来源字体以显示被混淆的原始码点；标题应使用普通阅读字体。 |
| 轻小说百科（LNovel） | 正文清理 HTML 后返回 `SourceChapter(text)`，没有 `fontFamily`（`lib/sources/lnovel_source.dart:195-243`）。 | 标题来自详情页目录链接的普通文本（`lib/sources/lnovel_source.dart:147-171`）。 | `chapterFont` 为空时应使用设置里的阅读字体。 |

公共路由按书籍 ID 选择书源。`chapterContent` 保存每章返回的 `fontFamily`，`chapterFont(aid, cid)` 再提供给阅读器（`lib/sources/book_source.dart:5-20`、`lib/sources/source_api.dart:48-60,98-105`）。轻书架的 WOFF2 解压后注册；正文字符串本身没有在 Dart/Rust 入口做 Unicode 转换（`lib/sources/light_novel_shelf_source.dart:280-302`、`rust/src/api/font.rs:1-13`）。

分页器以 `ReaderCubit._paginateContent` 解析出的同一 family 测量正文，并保存到 `ReaderLoaded.fontFamily`（`lib/pages/novel/reader_cubit.dart:357-394,430-452`）；页面从该字段构造正文样式（`lib/pages/novel/reader_page.dart:386-398`）。`FontSettingsState.readerFamily` 独立于全局界面字体，`resolveReaderFamily` 明确让章节字体优先（`lib/cubits/font_settings_cubit.dart:20-30`）；导入阅读字体只监听 `readerFamily` 变化并复用已加载正文重新分页（`lib/pages/novel/reader_page.dart:92-98`、`lib/pages/novel/reader_cubit.dart:154-207`）。

原问题的页眉根因是 `ReaderPaperLeaf` 直接用正文 `TextStyle` 排标题，正文 `chapterFont` 因而也画普通目录标题。当前工作树中根代理已把 `titleFontFamily` 单独传入标题（`lib/widgets/reader_paper_view.dart:17-42,111-128`；阅读设置来自 `lib/pages/novel/reader_page.dart:386-394`），保留正文样式和来源字体不变。旧 HTML 阅读页正文同样按 `chapterFont ?? readerFamily` 选择字体（`lib/pages/novel/html_reader_page.dart:560-569,486-509`）；截图中的左上页眉属于双页 `ReaderPaperView` 路径。

## 普通源是否另有不生效问题

按当前代码，文库8和 LNovel 返回的 `SourceChapter.fontFamily` 为空，所以阅读字体应传入分页和正文绘制。若这两源在确认**阅读**字体已导入后仍完全不变，属于静态源码目前解释不了的另一项运行时问题，应分别按书源复现并检查 `ReaderLoaded.fontFamily`；不能由轻书架的混淆字体优先级推出三源都不生效。

全局界面字体和小说阅读字体是两个设置。`readerFamily` 只取 `reader` 设置或内置默认值，不会从全局 `appFamily` 继承（`lib/cubits/font_settings_cubit.dart:20-30`）。因此只切换全局字体时，小说正文保持原样是当前设计；设置页也为两个 scope 分别选择预览字体（`lib/pages/home/font_settings_page.dart:102-117`）。

## 真实轻书架字体与顺序映射假设

### 文件和表结构：静态检查结果

本次检查的是实际服务返回的轻书架 WOFF2：`build/font-diagnosis/shelf-20541.woff2`，1,058,360 bytes，SHA-256 `6ea49dda1349bf1697cc26f114e7deefcb8e87280c474fc389caeb00e0498d1b`。FontTools 解压后读到 8,040 glyph、7,510 个 cmap 映射、单个 `(platform=3, encoding=1, format=4)` cmap；`post` 为 3.0，name 表没有可读名称，OS/2 vendor 为 `BDFZ`、family class 2567、PANOSE `(3,0,5,2,0,0,0,0,0,0)`、unitsPerEm 1024。由 FontTools 显示的 `uniXXXX` 名称是按 cmap 合成的 glyph order 名称，不能当作原字体的语义 glyph 名。

当前 cmap 里有 7,001 个 CJK Unified codepoint、95 个 ASCII 和 414 个其他字符，没有 PUA。7,001 个 CJK cmap 键对应 7,001 个互不重复的 GID，范围恰为 410–7410，连续且与非 CJK cmap GID 不重叠。当前文件的 Unicode 排序到 GID 顺序 Spearman 相关为 0.658；按 GB2312 字节顺序排序则为 0.296（7,060 个可编码项）。这些统计不支持把 GID 直接视为 GB2312 序号，也不能单独给出 Unicode 解码表。

### 当前 CJK 次序假设与短样本

可复核的候选变换是：对当前字体 cmap 的 CJK **键**按 Unicode 升序排列；对这些键对应的 GID 按数值升序排列；建立这两组排序项的 rank 对应。章节里的输入 CJK codepoint 经当前字体 cmap 得到 GID 后，再以该 GID 的 rank 取回排序后的 CJK codepoint。它使用每个字体自己的 cmap，因此不会假设不同 Font URL 的输入码点到 GID 映射相同。

`build/font-diagnosis/shelf-20541-sample.json` 当前是与该 WOFF2 配对的 HTML strip 后 80 字符样本，61 个汉字全部在当前 cmap 覆盖范围内，没有缺失的 CJK GID。对本样本运行上述变换得到 80 个字符、61 个汉字，其中 50 个 codepoint 改变。样本 SHA-256 为 `eae97ff2aa6e0607d2212572ca6770c9a3712a02810e85a9dd3b791e39fbf48f`。诊断脚本只打印 codepoint 和计数，不输出章节原文。根代理报告其人工核对了 QA 候选的首 80 字符并认为与预期一致；这是对该短样本的人工证据，不是独立取得的同字体原始 cmap 基线。短样本也不能证明整张 7,001 项映射或未来所有 Font URL 都正确。

父代理提供的另一 Font URL 探针中，“第一章我你这是日文中文”有 9/10 个不同字符的 GID 与当前文件不同；旧 WOFF2 已被替换，无法复查完整表。这表明不能缓存一个静态 `cp→GID` 字典来跨字体使用；解码必须针对当前响应字体建立映射。它尚不能证明不同响应的 glyf/GID 序列稳定。

### 本地基线比对和证据边界

`build/font-diagnosis/compare_glyph_outlines.py` 用真实样本前 20 个不同、非空 glyph 做轮廓比较，流式扫描本机 Windows 字体、仓库原字体和 QA 字体；未按 vendor 过滤。共扫描 389 个字体文件、413 个 face，其中 412 个含 glyf，64 个有较大 CJK cmap 覆盖。20 个样本 glyph 在这些独立候选里没有一个获得精确 outline match。这个结果只说明当前本机/仓库没有找到对应的未混淆原字体基线，不排除未安装的原始字体或服务端算法。

`build/font-diagnosis/shelf-order-candidate.ttf` 是按上述排序假设由目标字体生成的 QA 候选；它对目标 20/20 精确匹配是构造结果，属于循环检查，不是源字体识别证据，已从基线扫描范围排除。原本相近的 vendor/class 也不足以认定同源：实际源字体 PANOSE 与本机等线、方正舒体、方正姚体均不同。

因此，现有证据**与“服务端扰动 cmap 映射而保留可读 glyf/GID 次序”相符**：公开客户端加载配套字体后直接渲染原章节；当前顺序变换也能处理配对短样本。但单靠 cmap、GID 连续性和短样本不能严格证明所有混淆仅在 cmap，或保证整本/未来字体都按相同 Unicode 顺序。OpenType cmap 只定义 codepoint→GID，glyf 存轮廓；要独立证明语义仍需原始同字体 cmap，或独立已知明文与编码正文对照。

### 可用于白名单识别的字体指纹及边界

本文件的 cmap 独立 CJK glyph-vector 指纹为 `ad14277a784ef2e6541691cf06a5ade20a016260d343239d2856f86f22dcbff3`。`build/font-diagnosis/analyze_cjk_order_hypothesis.py` 按 GID 顺序，对 CJK glyph 的轮廓点（按 unitsPerEm 归一化后量化到 1e-6）、contour endpoints、advance width 和 side bearing 计算 SHA-256，不纳入 cmap/name/post。若服务只扰动 cmap 而保持 glyf/GID 次序，此指纹应稳定；目前只保存一份真实 WOFF2，所以**跨随机 Font URL 的稳定性尚未验证**，这个值只可作该样本实验标识，不能直接发布为生产白名单。

如果以后采用解码，建议只允许轻书架来源且 glyph-vector 指纹经过至少两份独立响应确认稳定的字体；解析后还要断言 CJK 键数、唯一 GID 数、连续范围、无重复映射，并要求正文每个 CJK 输入码点都在当前 cmap 且解到范围内。任何不满足项都应整章回退为原 `chapterFont` 渲染，不能部分解码或套用户字体。ASCII 和标点保持原文的行为也应由多段真实样本单独验证；当前 80 字符样本里 U+300C/U+300D/U+3002 等未按 CJK 假设变换。未知指纹和其他书源继续使用当前路径。

### 官方实现和可复用输入

官方 [LightNovelShelf Flutter 字体仓库](https://github.com/LightNovelShelf/Flutter/blob/main/lib/data/repositories/reader_font_repository.dart) 的注释说明章节正文字形由服务端混淆，客户端把配套 WOFF2 解压并注册后按族名排版。官方 [GetNovelContent 调用](https://github.com/LightNovelShelf/Flutter/blob/main/lib/data/api/api_client_catalog.dart#L827-L851) 发送 `Bid`、`SortNum` 和可选 `Convert`；该客户端没有暴露 Unicode 解码参数，这不排除服务器有未记录选项。开源 [Novella reader-font-loader](https://github.com/celia-sh/Novella/blob/main/apps/mobile/src/services/reader-font-loader.ts) 保留空的 `readerInvisibleCodepoints`，并注释 WebView 原样渲染章节、无需抽取字符；[use-reader-chapter](https://github.com/celia-sh/Novella/blob/main/apps/mobile/src/hooks/use-reader-chapter.ts) 也只提交书籍、章节序号和转换模式。

- 轻书架实际字体：`build/font-diagnosis/shelf-20541.woff2`。
- 配对 80 字符编码样本：`build/font-diagnosis/shelf-20541-sample.json`。
- 设备截图：`D:\Tencent Files\3062278642\nt_qq\nt_data\Pic\2026-10\Ori\81ef8beab6909bb8febc1045f0cb9b5f.jpg`（正文与乱码页眉）和 `D:\Tencent Files\3062278642\nt_qq\nt_data\Pic\2026-10\Ori\90de17f32ae1e8d742ddb6813931a54c.jpg`（字体设置预览）。
- QA 假设候选（由该字体按顺序假设生成，不可用于独立基线验证）：`build/font-diagnosis/shelf-order-candidate.ttf`；可视化：`docs/qa/0.1.11/shelf-order-hypothesis.png`。
- 用户提供的颜体仅用于 QA：`build/font-qa/YanZhenQingDuoBaoTaBei-2.ttf`；SHA-256 `0323c2797af095e4130d8103d5a8a7968a6f040665ec8d299c24f4dfb34ea773`，不打包。
- 普通 Unicode 阅读文本和字体设置覆盖见 `test/reader_text_layout_test.dart:14-32`、`test/lnovel_source_test.dart:64-85`、`test/font_settings_test.dart:186-198`、`test/multi_source_test.dart:93-113`。这些测试不是实际轻书架混淆正文的整章回归。

离线分析脚本：`build/font-diagnosis/analyze_shelf_font.py`（cmap、表和样本统计）、`build/font-diagnosis/analyze_cjk_order_hypothesis.py`（rank 映射不变量与 cmap 独立 glyph-vector hash）、`build/font-diagnosis/compare_glyph_outlines.py`（413 face 流式样本轮廓比对）。本次没有构建/运行 Android、没有运行现有测试，也没有改生产代码或现有测试。

## 现有验证覆盖和缺口

`test/font_settings_test.dart:186-198` 只验证 `resolveReaderFamily('ShelfEncoded')` 保留来源 family；它没有真实章节字体或中文码点映射。当前工作树新增的 `test/reader_title_font_test.dart:10-53` 用模拟 `ShelfObfuscation` 正文分别验证默认/导入阅读字体只应用到标题，正文仍保留来源 family；它没有真实 WOFF2/cmap。轻书架章节测试的 mock 只给 `Content`，没有 `Font`（`test/multi_source_test.dart:93-113`）。LNovel 测试覆盖普通中文 HTML 与图片顺序，但没有字体断言（`test/lnovel_source_test.dart:64-85`）。分页测试的中文文本是普通 Unicode 并加载内置字体（`test/reader_text_layout_test.dart:14-32`），不是完整轻书架源回归。
