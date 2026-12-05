# 哔哩轻小说公开 API 探测

日期：2026-10-13  
仓库：D:/Projects/LiteTale  
探测目标：https://lnovel.animes.garden  
上游固定提交：[yjl9903/lnovel@3cfe39a80621fea4ee2ec3384ee631ec793b9a42](https://github.com/yjl9903/lnovel/commit/3cfe39a80621fea4ee2ec3384ee631ec793b9a42)

## 结论

API 在本次匿名探测中可用：health、contexts、周点击榜、作品详情、分卷目录、章节正文六个 GET，在系统代理和直连两种传输下都返回 HTTP 200。探测时间为 2026-10-13 12:09 UTC；每个响应最多读取 1 MiB，单请求 15 秒。只保存字段摘要、响应字节数和正文字符数，没有保存章节 HTML 或图片地址。

返回模型与现有有限 JSONPath 相容于“字段读取”，但完整书源不能由现有规则无改接入。两个缺口是：榜单行只有 nid、没有详情 URL，规则引擎不能把 nid 插入 URL；作品详情含多个 volumes，每个卷还要单独请求章节列表，而现有目录执行器只接受一条目录 URL，RuleBookSource 也只构造一个名为“目录”的卷。因此建议新增独立的哔哩 API 适配器，稳定 ID 例如 bili_ln_api；保留当前 lnovel 身份及 lnovel.tw 来源。

## 上游路由与返回字段

固定提交中的路由注册位于 [apps/server/src/app.ts](https://github.com/yjl9903/lnovel/blob/3cfe39a80621fea4ee2ec3384ee631ec793b9a42/apps/server/src/app.ts#L87-L100)，API 处理器位于 [apps/server/src/bilinovel/index.ts](https://github.com/yjl9903/lnovel/blob/3cfe39a80621fea4ee2ec3384ee631ec793b9a42/apps/server/src/bilinovel/index.ts#L185-L365)。

- GET /health：{ok,message}。
- GET /api/bili/contexts：data.contexts[]，调度上下文诊断接口。
- GET /api/bili/top/:sort?page=N：榜单；weekvisit 是可用 sort。无 page 时默认为第 1 页。
- GET /api/bili/novel/:nid：data 含 nid/name/authors/labels/description/cover/volumes/updatedAt。volumes[] 含 nid/vid/title/cover/volume。
- GET /api/bili/novel/:nid/vol/:vid：data 含卷信息及 chapters[]；章条目含 nid/vid/cid/title。
- GET /api/bili/novel/:nid/chapter/:cid：data 含 nid/vid/cid/title/content/images；content 为 HTML。

这些字段由上游 [packages/bilinovel/src/novel.ts](https://github.com/yjl9903/lnovel/blob/3cfe39a80621fea4ee2ec3384ee631ec793b9a42/packages/bilinovel/src/novel.ts#L11-L45) 定义。榜单 TopNovelItem 有 nid/title/cover/author/...，没有 detailUrl；分页参数在 [packages/bilinovel/src/top.ts](https://github.com/yjl9903/lnovel/blob/3cfe39a80621fea4ee2ec3384ee631ec793b9a42/packages/bilinovel/src/top.ts#L58-L75) 和 parseTopFilter 中处理。固定提交没有发现搜索路由；/api/bili/novels 是数据库索引，不是关键词搜索。当前建议只声明周点击榜发现，不声明搜索能力。

## 实测结果

每条均为匿名 GET。表中的字节数为 JSON 响应体大小；各传输模式数值相同。逐次耗时及字段摘要见 [probe-summary.json](../../../build/optimization-2026-10/bili-probes/probe-summary.json)。

| 路由 | 系统代理 | 直连 | 实测关键字段 |
| --- | ---: | ---: | --- |
| /health | 200 / 44 B | 200 / 44 B | ok=true，message=lnovel.animes.garden |
| /api/bili/contexts | 200 / 3,557 B | 200 / 3,557 B | JSON 有效，contexts 43 条 |
| /api/bili/top/weekvisit | 200 / 28,734 B | 200 / 28,734 B | data.items 30 条；首项 nid=5428，有标题、封面 |
| /api/bili/novel/4649 | 200 / 1,927 B | 200 / 1,927 B | nid=4649，标题“玩乐关系”，作者 2 人，简介 274 字符，封面存在，卷 5 个 |
| /api/bili/novel/4649/vol/274116 | 200 / 2,181 B | 200 / 2,181 B | vid=274116，卷名“玩乐关系 1”，章节 15 条 |
| /api/bili/novel/4649/chapter/274117 | 200 / 2,691 B | 200 / 2,691 B | cid=274117，标题“插图”，正文 HTML 879 字符，图片 14 张 |

274116 与 274117 是从上游示例请求和实测卷目录相互核对的 ID。章节摘要不含正文内容；该章是插图章，879 字符长度不能代表普通文字章的长度。

## 书源定义建议与引擎适配

如果只看字段路径，规则可直接使用以下 JSONPath：榜单 $.data.items[*]，榜单条目 $.nid / $.title / $.cover；详情 $.data.name / $.data.description；详情卷数组 $.data.volumes[*]；卷章节数组 $.data.chapters[*]；正文 $.data.content。规则解析器允许 $.a.b 与 $.a.b[*]，可读取这些字段。

但这还不是可导入、可工作的 v1 书源 JSON：

1. rules.discover.items.fields.detailUrl 是必需运行时字段，榜单模型没有 URL。引擎只做 JSONPath 取值，不支持把 nid 插入 https://lnovel.animes.garden/api/bili/novel/{nid}；URL 模板白名单也没有 nid/vid/cid。
2. RuleSourceEngine.detail() 只收到既有 bookUrl，之后 catalog() 只请求一次 tocUrl。把小说详情的 volumes[*] 直接当章节会丢失层级；卷对象自身没有章节 URL。
3. 每个 volume API 请求一次才得到该卷的 chapters[*]，正文 URL 还需要 nid 与 cid。当前 RuleCatalog 是扁平章节列表，RuleBookSource.detail() 固定建立单一 Volume(title: "目录")。

建议实现映射关系（这是供适配器消费的路由草图，不是当前 litetale-rule-source v1 JSON，也不要导入 assets/book_sources）：

~~~json
{
  "sourceId": "bili_ln_api",
  "baseUrl": "https://lnovel.animes.garden",
  "discover": {
    "url": "/api/bili/top/weekvisit",
    "items": "$.data.items[*]",
    "id": "$.nid",
    "title": "$.title",
    "cover": "$.cover",
    "author": "$.author",
    "description": "$.description"
  },
  "detail": {
    "url": "/api/bili/novel/{nid}",
    "title": "$.data.name",
    "description": "$.data.description",
    "cover": "$.data.cover",
    "volumes": "$.data.volumes[*]"
  },
  "volume": {
    "url": "/api/bili/novel/{nid}/vol/{vid}",
    "title": "$.data.name",
    "chapters": "$.data.chapters[*]"
  },
  "chapter": {
    "url": "/api/bili/novel/{nid}/chapter/{cid}",
    "title": "$.data.title",
    "contentHtml": "$.data.content",
    "images": "$.data.images"
  }
}
~~~

让适配器用 nid 生成站内作品 API URL，以 vid 逐卷取目录，并按原顺序构造多个原生 Volume；章节引用保留 (nid,cid)，按需请求正文。源 ID 独立使用 bili_ln_api，不复用 SourceId.lnovel。若坚持走通用规则 JSON，需要先扩展 schema/engine：增加受控 ID→URL 插值、卷级目录展开和保留卷层级的结果模型，再提供导入样例。

建议沿用现有规则网络上限：单请求 10 秒、详情目录操作总计 30 秒、每响应最多 2 MiB、同源最多 4 次跳转；卷请求串行且最多 12 卷，超过上限显式报错，不静默截断。章节按需单请求，不主动预取全本；正文仅读取 API 返回的该章。榜单分页可由适配器构造 ?page=N，但本次只实测默认第 1 页，不把后续页或搜索宣传为已验证。

## 桥复核

**实际文件：** 阅读了 lib/sources/rules/rule_source_definition.dart、rule_source_engine.dart、rule_book_source.dart、assets/book_sources/bundled.json、docs/qa/optimization-2026-10/S2-source-import.md、lib/sources/lnovel_source.dart。旧适配器在 [lnovel_source.dart](../../../lib/sources/lnovel_source.dart#L14) 使用 https://lnovel.tw/ 与 SourceId.lnovel，不是本次 lnovel.animes.garden API。探测脚本和摘要是 [probe.ps1](../../../build/optimization-2026-10/bili-probes/probe.ps1) 与 [probe-summary.json](../../../build/optimization-2026-10/bili-probes/probe-summary.json)。

**执行命令与结果：**

- git status --short --branch：当前为 feat/expressive-sources...origin/feat/expressive-sources [ahead 2]，仓库已有大量修改及未跟踪文件；本任务未回滚或覆盖它们。
- Invoke-RestMethod -Uri 'https://api.github.com/repos/yjl9903/lnovel/commits/main' -TimeoutSec 20：固定 main SHA 为 3cfe39a80621fea4ee2ec3384ee631ec793b9a42，提交时间 2026-10-08T19:07:55Z。
- 用该 SHA 请求 GitHub tree 与 raw.githubusercontent.com 上述路由、模型、示例文件：成功；例子路由与模型源码吻合。
- 创建脚本后在仓库根目录执行脚本中的实际调用 `& $path`（$path 指向 build/optimization-2026-10/bili-probes/probe.ps1）：12 个匿名 GET（6 路由 × system proxy/direct）全部 HTTP 200；上限 1 MiB/响应、15 秒/请求。系统代理为 http://127.0.0.1:10808，本地代理未提供或导出任何凭据。

**失败 / 未测：** 本次必测端点没有失败。未测试 force=1、其他 sort、page=2、其他作品与普通文字章；未发现或验证关键词搜索路由。API 实际部署的提交 SHA 未由响应头证明，因此代码结构固定到上述 GitHub SHA，线上字段仅代表本次实测时点。

**风险：** 上游 API、作品状态和字段会变化。源码显示详情/卷/章节 GET 在缓存未命中时可能启动后台更新任务；GET 对客户端只读，但服务端并非保证零副作用。探测响应摘要仅保留公开必要字段，不含 Cookie、令牌、正文 HTML 或图片 URL。

**主代理需复核：** 采用新 bili_ln_api 身份、不要改写 lnovel；确认 UI/SourceBookDetail 支持多个原生卷；确定 12 卷超限时显式失败；校验正文 HTML 图片清理、章节 ID 的 (nid,cid) 稳定编码，以及新适配器是否复用现有 RuleBookSource 的同源/响应大小/超时边界。
