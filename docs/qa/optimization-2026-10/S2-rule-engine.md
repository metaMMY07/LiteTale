# S2 规则书源解析与执行器

> 主代理最终整合：注册层、文件/链接导入 UI、三个内置定义和 BookSource 适配器已接线，见 S2-source-import.md / S3-bundled-sources.md。最终引擎回归 16 项通过，全量 325 项通过；以下“未接线”是原始 worker 报告。CSS 字段增加 `css::scope` 以选择当前条目自身；可选 `matchText` 对候选元素 trim 后的完整文字做精确匹配（如“下一页”），无匹配即不分页。HTTPS 规则遇到同 host 的 HTTP 链接会升级回 HTTPS，跨站、降级跳转仍受原有校验。

日期：2026-10-13。范围：独立的规则模型、受限 Legado JSON 转换、只读请求执行和离线测试。未修改 `BookSource`、`source_api.dart`、UI、持久化或依赖配置。

## LiteTale JSON v1

一个文件可包含单个对象或对象数组。`schemaVersion` 当前只接受 `1`；字段名、操作能力和选择器都逐项校验，未知字段、未知版本、无效选择器和不支持语法会返回带书源 ID 的错误。

```json
{
  "schema": "litetale-rule-source",
  "schemaVersion": 1,
  "source": {
    "id": "sfacg-public",
    "name": "SF轻小说",
    "baseUrl": "https://www.example.org/",
    "version": "1.0.0",
    "charset": "utf-8"
  },
  "rules": {
    "discover": {
      "url": "/books?page={{page}}",
      "items": {
        "selector": "css:.book",
        "fields": {
          "title": {"selector": "css:.title", "value": "text"},
          "detailUrl": {"selector": "css:a.detail", "value": "attr", "attribute": "href"},
          "coverUrl": {"selector": "css:img.cover", "value": "attr", "attribute": "src"}
        }
      },
      "pagination": {
        "next": {"selector": "css:a.next", "value": "attr", "attribute": "href"}
      }
    },
    "detail": {
      "url": "{{bookUrl}}",
      "fields": {
        "title": {"selector": "css:h1", "value": "text"},
        "author": {"selector": "css:.author", "value": "text"},
        "coverUrl": {"selector": "css:img.cover", "value": "attr", "attribute": "src"},
        "catalogUrl": {"selector": "css:a.catalog", "value": "attr", "attribute": "href"}
      }
    },
    "catalog": {
      "url": "{{tocUrl}}",
      "items": {
        "selector": "css:.chapter",
        "fields": {
          "id": {"selector": "css:a", "value": "attr", "attribute": "href"},
          "title": {"selector": "css:a", "value": "text"},
          "url": {"selector": "css:a", "value": "attr", "attribute": "href"}
        }
      },
      "pagination": {
        "next": {"selector": "css:a.next", "value": "attr", "attribute": "href"}
      }
    },
    "content": {
      "url": "{{chapterUrl}}",
      "fields": {
        "content": {"selector": "css:#reader", "value": "html"}
      },
      "pagination": {
        "next": {"selector": "css:a.next", "value": "attr", "attribute": "href"}
      }
    }
  }
}
```

`search` is optional; a discovery-only source is valid. `search`, when declared, must have a `{{query}}` or `{{key}}` URL variable. URL variables are `{{query}}`, `{{key}}`, `{{page}}`, `{{bookUrl}}`, `{{tocUrl}}`, `{{chapterUrl}}`, and `{{id}}`; inserted values are encoded. URL fields and extracted links are resolved relative to the page that contained them. Followed requests and redirects must remain on the source origin.

Selectors require an explicit prefix. CSS uses `css:<selector>`. JSON supports only `json:$`, `json:$.a.b`, and `json:$.a.b[*]`; all selectors in one operation must use the same response format. A field uses `value: text`, `html`, or `attr`; `attr` also requires a simple `attribute` name. List operations use `items.selector` plus `items.fields`; detail and content use top-level `fields`. The `pagination.next` field uses the same field form.

Capabilities are derived from validated operation rules. `cover` is declared when a supported book/detail rule has `coverUrl`; `images` is declared when content is extracted as HTML. A catalog chapter always carries separate `id`, `title`, and absolute `url`, so chapter identity is not reduced to a numeric ID.

## Legado compatibility

`RuleSourceDefinition.fromLegadoJson` converts only this subset: `bookSourceUrl`, `bookSourceName`, optional `id`/`bookSourceVersion`/`charset`; optional `searchUrl` + `ruleSearch`; optional `exploreUrl` + `ruleExplore`; `ruleBookInfo`; the complete `ruleToc.chapterList/chapterName/chapterUrl` trio; and `ruleContent.content`. List rules support `bookList`, `name`, `author`, `bookUrl`, `coverUrl`, `intro`, and `lastChapter`. Detail fields support name, author, coverUrl, intro, lastChapter, kind, and tocUrl. Rule selectors support CSS or the JSONPath subset above; field suffixes support `@text`, `@html`, `@href`, `@src`, `@data-src`, and `@content`.

JavaScript, XPath, rule pipelines/filters, login, arbitrary headers/cookies, encryption, and unknown operation fields are rejected. `toJson()` writes a validated Legado conversion as LiteTale v1. Its optional `id`, `name`, and `version` parameters and `withIdentity()` support renamed copies without changing rules.

## API and execution bounds

Import `package:wild/sources/rules/rule_source.dart`. Parse one source with `RuleSourceDefinition.fromJson(...)` or convert Legado with `fromLegadoJson(...)`. `parseRuleSourceImport(String)` (also exposed as `validateRuleSourceBatch`) accepts a single source or list and returns one indexed success/error record per member; repeated IDs fail the later entry without hiding earlier valid sources.

`RuleSourceEngine` exposes `discover()` (first-page list shorthand), `discoverPage({page, nextPageUrl})`, `search(query, {page, nextPageUrl})`, `detail(bookUrl)`, `catalog(tocUrl, {detailUrl})`, and `chapter(chapterUrl, {detailUrl})`. `discoverPage` and `search` return one page at a time as `RulePage<T>` with `items`, `reachedEnd`, and an absolute `nextPageUrl`; pass that URL back to fetch the next page. Catalog and chapter next pages are combined automatically under the page limit. `RuleSourceDetail`, `RuleChapterRef`, `RuleCatalog`, and `RuleSourceChapter` are app-independent DTOs. `RuleSourceChapter.contentHtml` has scripts, frames, embedded objects, forms, event handlers, inline styles, and unsafe URL schemes removed; image URLs are made absolute and also returned as `RuleSourceImage` entries.

The transport seam is `RuleSourceTransport.get(uri, timeout, maxBytes)`, so tests can stay offline. The default transport sends GET only, supplies no cookies or authorization, disables automatic redirects, and reads response bytes under a limit. Defaults are 10 seconds per request, 30 seconds per operation, 2 MiB per response, 12 pages, and 4 redirects; caller-provided bounds are capped at 60 seconds per request, 2 minutes per operation, 20 MiB, 50 pages, and 8 redirects. Catalog/content auto-pagination detects repeated URLs and search/discovery reject a next link that points to the same page; because list pagination is caller-driven, the UI should retain already-used `nextPageUrl` values across calls. Redirect loops and off-origin redirects fail explicitly. Literal file URLs and localhost/private IP hosts are rejected. The engine does not fetch cover or image binaries; it returns safe HTTP(S) references for the caller.

## 桥复核

| 文件 | 检查与实际结果 |
|---|---|
| `lib/sources/rules/rule_source_models.dart` | 新增能力、书目、详情、目录、正文、图片、分页 DTO 和来源错误类型；被下列离线测试使用。 |
| `lib/sources/rules/rule_source_definition.dart` | 新增严格 LiteTale v1 校验、Legado 子集转换、规范序列化、改名/另存 ID 与批量逐项验证；JSON、CSS/JSONPath、Legado、重复 ID、未知版本、脚本、XPath、无效地址和序列化测试通过。 |
| `lib/sources/rules/rule_source_engine.dart` | 新增可注入 GET transport、超时/字节/页面/跳转界限、分页循环检测、UTF-8/GBK 解码、链接解析和 HTML 清理；对应离线 fixture 测试通过。 |
| `lib/sources/rules/rule_source.dart` | 新增公共 barrel export，供主代理接入。 |
| `test/rule_source_engine_test.dart` | `flutter test --no-pub test/rule_source_engine_test.dart`：14 项通过；覆盖中文 CSS、JSONPath、搜索手动分页、详情/目录/正文分页、循环和分页上限、Legado、重复/未知 schema/字段、坏 JSON、脚本拒绝、GBK、响应超限、超时及重定向。 |
| 上述 Dart 文件 | `flutter analyze --no-pub lib/sources/rules test/rule_source_engine_test.dart`：No issues found。 |

本轮工具执行需设置 `PUB_CACHE=D:/CodexToolchains/pub-cache`。未设置时首次 Flutter 命令尝试使用默认 C 盘 Pub 缓存并因跨盘临时目录重命名失败；改用指定缓存及 `--no-pub` 后分析和测试均通过。测试全部由注入的离线 fixture 提供，没有声称在线站点通过。

主代理可在自己的注册层把已验证的 `RuleSourceDefinition` 包成 `BookSource`，映射 `discover/search/detail/catalog/chapter` DTO，并按 `toJson(id: ..., name: ...)` 保存导入规则。当前实现没有持久化、UI、文件/HTTPS 导入交互或现有 `BookSource` 适配器。

未测与风险：没有访问候选站点或设备网络，没有构建 APK；现实站点 DOM、反爬和编码需逐站验证。域名按 URL 文本校验并限制同源，但没有将 DNS 解析结果固定到连接，因此恶意 DNS 重绑定仍需平台网络层进一步防护。外部封面/插图链接只被解析和返回，调用端需继续采用自身网络策略。Legado 仅覆盖列明字段，遇到未列入子集的规则会拒绝。

### 桥复核追加（2026-10-13）

| 文件 | 检查与实际结果 |
|---|---|
| `lib/sources/rules/rule_source_engine.dart` | 修正本机/私网 IPv6 判定：`fc`/`fd` 前缀只在 host 含 `:`（IPv6 字面量上下文）时识别，避免误拒绝普通公开域名 `fc2.com`。 |
| `lib/sources/rules/rule_source_definition.dart` | 定义侧已将 `fc`/`fd` 检查限制在含冒号的 IPv6 分支。Legado 无显式 id 时，现在以规范化后的转换规则、origin 和名称计算稳定摘要；Map 键顺序不影响摘要，同站同名但规则不同会生成不同 id。 |
| `test/rule_source_engine_test.dart` | 新增 `allows public fc domain in schema and source requests`：离线 fixture 通过，`fc2.com` schema 校验成功、请求 host 与相对详情 URL 正确。新增 `Legado defaults distinguish same-host rule sets deterministically`：离线测试通过，等价输入 ID 相同、规则不同 ID 不同。两条新增测试分别使用 `flutter test --no-pub ... --plain-name ...` 执行；最初用组合 plain-name 运行时未匹配任何测试，随后逐条精确选择并各自通过。 |

本次只运行上述两条新增离线回归，没有重跑既有 14 项，也没有访问在线站点。未新增未测结论：仍未验证公网 DNS 重绑定和真实站点行为；规则摘要仅覆盖实际转换到 LiteTale schema 的 Legado 规则，不参与身份的无关 Legado 元数据不会改变默认 id。
