# 哔哩上游章节解析源码复核

工作目录：`D:/Projects/LiteTale`  
上游仓库：`yjl9903/lnovel`  
固定提交：[`3cfe39a80621fea4ee2ec3384ee631ec793b9a42`](https://github.com/yjl9903/lnovel/commit/3cfe39a80621fea4ee2ec3384ee631ec793b9a42)

## 结论

固定提交的上游解析器确实有两类专门逻辑：根据章节 `cid` 对 20 段之后的直接子级 `<p>` 做确定性排列恢复，以及按特定 class / id 排除广告和图片扩展节点。章节 API 没有另一个“原始正文 / 已还原正文”字段；它返回上游处理后的 `content` 和图片清单。API 路由可以用 `?force=1` 跳过数据库缓存，但仍会调用同一章节解析工作流，不是第二份恢复后的内容。普通缓存命中时，路由返回已有章节记录，并安排刷新作品元数据；该分支没有安排刷新当前章节，因此旧章节内容可能一直被普通读取返回。

因此不能在适配器里再次执行上游排列算法：API 返回值本身已经过解析流程（缓存数据可能来自较早解析版本），再打乱会产生第二次置换。对于本次观察的 Re 序章，之前保存的结构摘要显示 API 内容只有无属性的 46 个纯 `<p>`，没有嵌套 class/style 或过滤标记；重复段落已经在适配器收到的 API 字段中。当前没有依据确定这些重复内容应删除、去重或重排。适配器无法可靠修复这个样本。

建议的最小限制是继续逐字保留 API `content` 的段落顺序和重复内容，不宣称正文经过客户端完整校验。若要判断 Re 章节是否只是旧数据库缓存，应由主代理决定是否在单次受控 QA 中使用 `?force=1` 核验新鲜上游结果；本次没有调用它。若新鲜结果仍异常，问题应回到上游解析器或上游站点内容，不能由客户端猜测。

## 固定提交中的相关逻辑

上游模型 `NovelChapterPagesResult` 只有 `nid`、`cid`、`title`、`content`、`images`，没有原始 HTML、段落映射、过滤原因或另一种规范化正文。[`packages/bilinovel/src/novel.ts` 第 40–46 行](https://github.com/yjl9903/lnovel/blob/3cfe39a80621fea4ee2ec3384ee631ec793b9a42/packages/bilinovel/src/novel.ts#L40-L46)

`fetchNovelChapterPages()` 逐页调用 `fetchNovelChapterPage()`，把每页的 `content` 串接为 `contents.join('')`、合并图片后返回；没有在聚合阶段去重或排序。[`packages/bilinovel/src/novel.ts` 第 199–260 行](https://github.com/yjl9903/lnovel/blob/3cfe39a80621fea4ee2ec3384ee631ec793b9a42/packages/bilinovel/src/novel.ts#L199-L260)

单页解析从 `.mlfy_main` 取文档，要求 `#mlfy_main_text > #TextContent` 和标题存在，然后调用 `extractChapterContent()`。图片列表从正文图片节点取 `data-src` 优先于 `src`。这些值形成章节结果，没有第二份原始内容字段。[`packages/bilinovel/src/novel.ts` 第 262–355 行](https://github.com/yjl9903/lnovel/blob/3cfe39a80621fea4ee2ec3384ee631ec793b9a42/packages/bilinovel/src/novel.ts#L262-L355)

`extractChapterContent()` 只收集容器的直接子级非空 `<p>`。它保留前 20 段；超过 20 段时，以 `cid * 126 + 232` 为 seed，通过线性同余 Fisher–Yates 洗牌 tail，再将段落放回目标位置。源码注释将它称为基于 `chapterId` 的确定性段落顺序恢复。[`packages/bilinovel/src/novel.ts` 第 560–646 行](https://github.com/yjl9903/lnovel/blob/3cfe39a80621fea4ee2ec3384ee631ec793b9a42/packages/bilinovel/src/novel.ts#L560-L646)

序列化容器直接子节点时会忽略注释；传给 `getNodeString()` 的节点若带有 `google`、`dag`、`ad-slot` class 子串，或 `hidden-images`、`show-more-images` id 子串，就会被丢弃。直接子级 `<p>` 会重建成 `<p>${innerHTML}</p>`，所以段落自身属性被去掉，但其内部 HTML 原样保留；因此嵌在段落内部的 span class/id 不会经这段过滤代码递归检查。图片会优先转用 `data-src`。这是上游明确写出的特定选择器规则，不是通用 CSS 计算，也没有通用 `display:none` / `visibility:hidden` 过滤。[`packages/bilinovel/src/novel.ts` 第 648–697 行](https://github.com/yjl9903/lnovel/blob/3cfe39a80621fea4ee2ec3384ee631ec793b9a42/packages/bilinovel/src/novel.ts#L648-L697)

服务端 `/api/bili/novel/:nid/chapter/:cid` 先查数据库；命中且没有 `force` 时直接返回缓存记录，并在后台触发 `updateNovel` 作品元数据刷新，而不是 `updateNovelChapter`。否则它调用 `updateNovelChapter` 工作流，并返回该工作流结果。`?force=1` 只绕过数据库命中分支，后续仍运行同一章节解析工作流。[`apps/server/src/bilinovel/index.ts` 第 349–395 行](https://github.com/yjl9903/lnovel/blob/3cfe39a80621fea4ee2ec3384ee631ec793b9a42/apps/server/src/bilinovel/index.ts#L349-L395)

工作流调用 `fetchNovelChapterPages()`，启用图片地址变换和 BBCode 转换，再写入章节数据库；因此 API 返回内容应视为这个管线的输出，而非未加工的来源页。[`apps/server/src/bilinovel/workflow.ts` 第 232–249 行](https://github.com/yjl9903/lnovel/blob/3cfe39a80621fea4ee2ec3384ee631ec793b9a42/apps/server/src/bilinovel/workflow.ts#L232-L249)

`createDocument()` 只使用 JSDOM 建立文档；没有额外隐藏元素清理。[`packages/bilinovel/src/utils.ts` 第 39–41 行](https://github.com/yjl9903/lnovel/blob/3cfe39a80621fea4ee2ec3384ee631ec793b9a42/packages/bilinovel/src/utils.ts#L39-L41)

路由挂载点把服务端 `bilinovelApi` 放在 `/api/bili/` 下；章节响应没有第二条还原版路由。[`apps/server/src/app.ts` 第 97–103 行](https://github.com/yjl9903/lnovel/blob/3cfe39a80621fea4ee2ec3384ee631ec793b9a42/apps/server/src/app.ts#L97-L103)

## 对 Re 序章问题的判断

固定提交中存在有意的段落排列恢复算法，说明随机乱序并非由客户端当前 `readerTextFromHtml()` 引入。它本身是否能正确还原原站段落，单凭算法注释和最终 API 样本无法证明；复核没有抓取或保存原站章节页作对照。之前四个匿名 API 请求的结果摘要在 `D:/Projects/LiteTale/build/optimization-2026-10/bili-probes/re-prologue-structure.json`：API `content` 是 1,349 字符、46 个裸 `<p>`，有 10 组重复块签名，没有可用于客户端识别隐藏段落的 class、style、hidden 标记或嵌套节点。

API 样本可能是经过上游算法的缓存结果，也可能是当前算法处理后的结果；`force` 路径可用于核对新鲜解析，但本次按委托要求没有请求原站或章节 API。没有章节正文被复制到本报告。

适配器未来可以考虑镜像上游明确的 `google` / `dag` / `ad-slot` class 和 `hidden-images` / `show-more-images` id 过滤，再清理属性；这只会处理 API 仍保留这些标记的章节，不会修复当前 Re 样本。适配器不得把 `cid` 洗牌算法二次应用于 API `content`，不得按全局重复内容去重，也不得猜测段落排列。

## 桥复核

实际本地资料与上游读取：

- 本地检查确认工作区没有 `vendor/lnovel` 或 `lnovel` 上游副本；既有 `BILI-API-probe.md` 固定提交与路由字段摘要、`BILI-adapter.md` 记录适配器行为，`re-prologue-structure.json` 仅有结构摘要。
- 固定提交官方源码只读读取六个唯一文件：`apps/server/src/app.ts`、`apps/server/src/bilinovel/index.ts`、`apps/server/src/bilinovel/workflow.ts`、`packages/bilinovel/src/novel.ts`、`packages/bilinovel/src/top.ts`、`packages/bilinovel/src/utils.ts`。每个 raw.githubusercontent.com 请求设置 `Invoke-WebRequest -TimeoutSec 12`，均 HTTP 200；读取源码只在命令内存中，没有落盘。
- 初次 GitHub REST tree 请求返回 rate limit exceeded；没有提供认证信息，也没有尝试登录。之后根据已有探测报告中的固定仓库路径，从固定 SHA 的 raw 文件核对。
- 没有发出哔哩 API、原站、章详情或榜单请求；没有运行 FlutterTest、没有模拟器操作，也没有修改生产代码、共享接线或版本。

失败与未测：

- 没有把上游“deterministic order restore”的正确性与原站页面独立比对；报告不把注释当成正确性的证明。
- 没有用 `?force=1` 刷新或比较 Re 章节；该 GET 可能启动上游工作流并更新远端数据库，留待主代理评估。
- 没有确认 Android 当前读到的 API 章节记录是否来自旧数据库缓存；章节 API 返回模型不含用于判定解析版本的字段。
- 没有发现可由适配器调用的另一份 raw-content 或 canonical-text 公开路由。

主代理可稳定交付的最小限制：保留上游 `content` 的原有次序与重复段落，不宣称客户端能恢复源文；把已知 Re 序章异常归为上游内容完整性未确认。若主代理批准后续验证，可先用一次 `?force=1` API 请求区分旧缓存与当前解析结果；若新结果仍重复，交由上游算法维护者处理，并由主代理决定书源入口是否继续保持实验状态。
