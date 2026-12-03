# 轻书架字形序号映射独立复核（0.1.11）

日期：2026-10-03（Asia/Taipei）  
判定：仅 QA 候选；没有可核对全部 Unicode 标签的同源原字体或官方原字表，不应推广到生产或其他字体。此复核未做截图视觉判断。按 root 当前决定保留轻书架原章节字体。

## 结论

对这份具体 WOFF2，fontTools 确认 CMap 有 7,001 个基本汉字映射，唯一且连续地落在 GID 410–7410；其他 509 个非汉字映射在该范围之外。候选 TTF 把同一组 7,001 个码点按 Unicode 升序配到升序 GID。候选与原 WOFF2 的物理 GID 顺序下字形轮廓、水平度量和 `maxp` 摘要均相同，非汉字 CMap 完全相同。给定的原样本在这一规则下可重复地产生 root 保存的解码文本文件。

这验证了**候选的结构与复现范围**，没有验证全部 7,001 个 GID 的字符标签。原字体 CMap 对 3,000 个汉字的 GID 与升序候选不同，另 4,001 个是相对该候选的固定点。官方公开源码只有请求正文、接收正文和直接应用章节字体的逻辑；没有找到字形编码器或完整 `GID → Unicode` 原字表。按 root 提供的信息，首 80 个标签在截图中由 root 视觉核对过；本报告没有查看截图，且这 80 个位置本身不足以证明其余 6,921 个位置。即便它们无误，也只占该 CJK 序列约 1.14%。

## 可复核的表摘要

只读脚本 [glyph_order_audit.py](../build/shelf-unicode-api/glyph_order_audit.py) 用 Python 3.12.8、fontTools 4.63.0 读取原始 WOFF2、QA 候选 TTF 与样本文件；不保存或改写任何字体或样本文本。字形指纹逐 GID 解出 composite glyph，规范化坐标到 1e-6 em 后哈希轮廓路径；这样可跨 WOFF2/TTF 容器重编码比较。本次轮廓路径逐 GID 完全相同。这个严格指纹会安全地拒绝部分轮廓点顺序不同但视觉等价的文件；它不是对所有可能轮廓重编码都不变的通用规范化算法。

| 检查 | 原始 `shelf-20541.woff2` | QA `shelf-order-candidate.ttf` |
|---|---|---|
| 文件 SHA-256 | `6ea49dda1349bf1697cc26f114e7deefcb8e87280c474fc389caeb00e0498d1b` | `3699b63e650d5f05655972c28a1ed587fdd4e2577c8fd9fd045e55722896a83a` |
| `maxp.numGlyphs` / UPEM / `post` | 8040 / 1024 / format 3 | 8040 / 1024 / format 3 |
| 最佳 CMap | 单个 platform 3 / encoding 1 / format 4；7,510 项；规范化映射摘要 `593972e117450c36e333a5c8faf02f3b0d61cf199e0237aaa11f67a680020ab8` | 同样 7,510 项；摘要 `856bc8dc6e48544637e08bf2ffde91d20f49ce89922270958bde76d3b0709161` |
| CMap 字符分布 | 7,001 CJK Unified、95 ASCII、88 Hiragana、88 Katakana、238 Other | 相同字符集合与分布 |
| 汉字到 GID | 7,001 个唯一项，GID 410–7410 无缺口；按源 Unicode 次序检查，邻项递增率 67.9714%，不是升序表 | 同一 7,001 个码点按升序映射到升序 GID；邻项递增率 100% |
| 与候选顺序映射相较 | 4,001 个固定点、3,000 个 CMap 项的 GID 不同 | 候选规则本身定义的顺序映射 |
| 非汉字到 GID 410–7410 | 0 项 | 0 项；非汉字 CMap 与源完全相同 |

`post` format 3 不保存常规 glyph names；FontTools 根据 CMap 合成的 glyph name 在两个文件间不同，不能把名称列表的差异当成物理 GID 重排。复核采用 GID 序号、展开后的轮廓和度量核对。原字体与候选的 `glyf`、`hmtx`、`maxp` 原表摘要均与任务给定值完全一致：

- `glyf`: `d6657887536b789920628cbc04b0fb3e3811998028de1b69fd0cce0de723c305`
- `hmtx`: `85475adbfa81fc3ae78829ac284e68a20121b57ac1bcb45f8384cab78f17ac6d`
- `maxp`: `db38c598a1146f0d21fbde599f460154ac27bbbc82d5b00b0b7f0baf1f4d5eb8`

跨格式的逐 GID 语义摘要也一致：轮廓 `53bb38f64fbe3207491390a77861df9efa4fd95d3a03b9890298300554d6621b`（8,037 个非空 glyph）、按 GID 的 `hmtx` `4137df2934037cedae6146d377354b7ac3bd104a2d336ac2c46403f76cbf9413`、`maxp` `c18154346bdf22cd7c64bb32e81cb289f21b55028c0a3683e2335f0c6565fd1c`。`cmap` 摘要不同是预期的映射改动；`head` 的 raw hash 也不同，检查到的差异是 checksum adjustment 与 modified timestamp，UPEM 和其他 head 语义字段相同。其他共同表的 raw hash 相同。

## 样本所能证明的范围

原始 [80 字符样本](../build/font-diagnosis/shelf-20541-sample.json) 含 61 个汉字出现、48 个不同汉字码点和 19 个非汉字字符。按“原字体 CMap 字符 → GID，再将该 GID 反查到按序号配对的汉字码点”的规则，脚本复现出的码点序列哈希为 `34bda9f456512a3fc69227ab71517c30c45489ed63e664740aa4855a135ed6ed`，与 [root 的既有解码产物](../build/font-diagnosis/decoded-order-sample.txt) 相同。所有 61 个样本汉字都能从该字体的 CMap 查到；非汉字保持原样。

这项相等只证明本脚本复现了 root 的既有候选结果，因为两者都使用同一排序假设；它不是独立的正确文本金标准。48 个不同汉字只覆盖 7,001 个候选位置的约 0.69%。其余字符、稀有字、标点、假名及章节以外的字体都没有由本样本验证。用户提供的首 80 个字形截图核对是单独的人工证据，本报告不判断截图内容。

## 官方源码核查

组织公开列表展示 Web、Flutter、OpenCC 和 epub.js；没有列出后端服务或章节字体编码器。固定提交的 [官方 Web 源码](https://github.com/LightNovelShelf/Web/tree/37df332b1ad6e324f94d50c2b5c76b0a471f1330)中，请求类型只列 `Bid`、`SortNum` 和可选简繁 `Convert`，响应包含 `Content` 与可选 `Font`；阅读器把 `Content` 交给 HTML sanitizer，并单独以 `Font` URL 建立 `@font-face`，正文样式直接使用该字体。这与“服务端返回正文加配套字体”吻合，但不能提供明文 Unicode 码点表。[具体类型](https://github.com/LightNovelShelf/Web/blob/37df332b1ad6e324f94d50c2b5c76b0a471f1330/src/services/chapter/types.ts#L3-L27)、[正文读取](https://github.com/LightNovelShelf/Web/blob/37df332b1ad6e324f94d50c2b5c76b0a471f1330/src/pages/Book/Read/Read.vue#L200-L210)、[字体加载](https://github.com/LightNovelShelf/Web/blob/37df332b1ad6e324f94d50c2b5c76b0a471f1330/src/pages/Book/Read/useReaderFont.ts#L7-L27)、[字体应用](https://github.com/LightNovelShelf/Web/blob/37df332b1ad6e324f94d50c2b5c76b0a471f1330/src/pages/Book/Read/Read.vue#L474-L507)。`UseGzip: true` 在同一仓库的传输层配合 `ungzip` 解压二进制响应，是传输压缩处理，不是文本字符映射。[transport/invoke.ts](https://github.com/LightNovelShelf/Web/blob/37df332b1ad6e324f94d50c2b5c76b0a471f1330/src/services/transport/realtime/invoke.ts#L14-L22)

官方 Flutter reader 同样明确写出正文字符经服务端混淆、需要章节字体显示，并将 WOFF2 解为引擎可用字体；该代码是字体解压／加载器，不是正文编码器或原 Unicode 表。[ReaderFontRepository](https://github.com/LightNovelShelf/Flutter/blob/fb215742b2f52e082eb62f6dda57f89662e314c8/lib/data/repositories/reader_font_repository.dart#L11-L17)、[WOFF2 解压调用](https://github.com/LightNovelShelf/Flutter/blob/fb215742b2f52e082eb62f6dda57f89662e314c8/lib/features/reader/woff2.dart#L33-L64)。对 Web 固定提交源码目录搜索 `font encoder/obfuscation`、`cmap`、`glyph` 未找到转换器或原字表；检查范围是公开前端仓库，不代表服务端私有代码。

未发现官方同源、未混淆基线字体或完整 Unicode 原字表；没有下载其他字体、扫描本机用户字体或把 OpenCC 简繁词典当作 glyph 顺序表。OpenCC 只处理简繁转换，不能当作字体 GID 的 Unicode 基线。

## 误映射条件与拒绝规则

排序推断依赖这份字体的 GID 布局与候选字符集合，OpenType 本身不要求 GID 按 Unicode 排列。以下任一变化都可能造成静默错字：

- 章节使用另一字体版本、子集、地区字形或 GID 顺序；即使家族名相同，也不能只凭字体名、`numGlyphs` 或 CJK 数量接受。
- CJK 字符集合有增删／替代：简繁转换、兼容汉字、扩展区、异体字或字体版本差异会改变排序槽位；缺一个码点就可能使后续配对偏移。
- CMap 有别的 subtable、别名、多码点对一 GID、GID 缺口或非汉字映射进入汉字 GID 范围，或正文包含此字体未列出的字符。
- 字体带 GSUB/GPOS/GDEF 或可变轴使最终字形不再与 CMap 直接对应；当前这份样本没有这些表，不代表别的章节字体也没有。
- 将 U+4E00–U+9FA0 之外的码点、假名、标点、HTML 实体或图片占位符错误地纳入汉字排序替换。

若未来另立实验白名单，最低拒绝门槛应同时核对：源 CMap 的 platform/encoding/format 和规范化完整摘要；汉字集合与 GID 410–7410 的一对一／无缺口条件；`maxp.numGlyphs`、UPEM；按 GID 的语义轮廓、`hmtx`、`maxp` 指纹；以及章节中实际出现的汉字均在已核验集合内。任何摘要、表结构或字符集合不符都应保留章节原字体并拒绝推断。此白名单能限制到已知字形族，却仍不能证明所有汉字的 Unicode 标签。

在推广排序映射前，仍需取得同源未混淆字体／官方完整字符表，或覆盖全部 7,001 个 GID 的独立 Unicode 金标准与可验证样本。没有这类基线时，首 80 字和单段样本不足以授权全字库自动还原。

## 复核产物

- 分析脚本：[glyph_order_audit.py](../build/shelf-unicode-api/glyph_order_audit.py)
- 官方 Web 源码归档与解包快照：`build/shelf-unicode-api/LightNovelShelf-Web-37df332b1ad6e324f94d50c2b5c76b0a471f1330.zip`、`build/shelf-unicode-api/web-37df332/`
- 官方 Flutter 源文件快照：`build/shelf-unicode-api/flutter-reader-font-repository.dart`、`build/shelf-unicode-api/flutter-api-client-catalog.dart` 等
