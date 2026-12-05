# 公开书源候选调研（2026-10）

审查日期：2026-10-13。所有请求均匿名执行，不带 Cookie、账号或登录态；早期站点探针单次超时为 8 秒，读书之家补测为 10 秒。候选来自站点自己的搜索/目录、作品详情和正文页面。通过标准是读到正文页的实际文本，不把首页、搜索页或图片响应当作正文通过。

## 结论

建议把 **SF轻小说** 和 **维基文库** 作为两条独立来源继续接入。SF 是中文轻小说站；维基文库是公有领域文学库，不是轻小说。本轮中文维基文库也跑通了“中文搜索 → 作品页 → 120 回目录 → 独立第一回正文”，英语版此前的 Alice 样例链路也已匿名通过。规则引擎限制 source URL 同源且只支持简单 CSS/JSON 选择器；SF 的站端搜索跨到 `s.sfacg.com`，所以本报告给 SF 配置目录发现加本机标题过滤，不配置跨域搜索。

| 来源 | 分类 | 本次链路 | 登录/挑战 | 适配判断 |
| --- | --- | --- | --- | --- |
| [SF轻小说](https://book.sfacg.com/) | 中文原创轻小说 | 站端搜索、作品页、目录页、章节正文均 200；可导入路径是目录逐页发现 | 样例无需登录；其他章节的 VIP/登录边界未测 | CSS 可用；列表图 `src` 是 HTTP 跨主机，草稿不映射封面 |
| [维基文库](https://zh.wikisource.org/) | 中文公有领域文学，非轻小说 | 中文搜索、作品页、120 回目录、独立第一回正文均 200 | 本样例无需登录/验证码 | MediaWiki 静态 HTML；中文样例作者节点缺失，简介与封面留空。英文版是同一 Wikimedia 后端，只算一个独立来源 |

另验证了 [Project Gutenberg](https://www.gutenberg.org/) 的搜索、详情与整本 HTML，见文末。它有清楚的书目元数据，但 12 个章节都在一个正文 HTML 内，当前不能当作已验证的逐章来源。

## 候选一：SF轻小说

站点入口来自 SF 官方页面和官方搜索脚本 [BookSearchBox.js](https://rs.sfacg.com/web/novel/js/v1/BookSearchBox.js)。公开搜索由 `s.sfacg.com` 提供，作品/目录/正文由 `book.sfacg.com` 提供；与文库8、轻书架和 `lnovel.tw` 的主机及页面结构独立。

规则引擎不能直接表达 SF 站端搜索：官方查询跑在 `s.sfacg.com`，作品数据在 `book.sfacg.com`，而 v1 URL 规则拒绝跨 origin。主代理已决定由应用逐页读取 SF 目录并在本机按标题过滤。可用的目录请求与页面 URL 为：

```text
baseUrl:       https://book.sfacg.com
discover.url:  https://book.sfacg.com/list/default.aspx?PageIndex={{page}}
detailUrl:     https://book.sfacg.com/Novel/{{bookId}}/
catalogUrl:    https://book.sfacg.com/Novel/{{bookId}}/MainIndex/
```

`sfEscape` 不是普通 UTF-8 `encodeURIComponent`。站方脚本对输入调用 ECMAScript `escape()`；“命运次元幻想”编码为 `%u547D%u8FD0%u6B21%u5143%u5E7B%u60F3`。完整实测查询 `https://s.sfacg.com/?Key=%u547D%u8FD0%u6B21%u5143%u5E7B%u60F3&S=1&SS=0` 返回 200、UTF-8、8,169 bytes。由于它与规则 baseUrl 不同源且 `%uXXXX` 不是 v1 模板替换语法，这个查询只作站端链路证据，不放进可导入规则。

CSS 字段建议：

| 页面 | CSS / 字段 | 备注 |
| --- | --- | --- |
| 目录页 | `.Comic_Pic_List` | 实测第一页 20 个作品卡片。卡片内 `a[href^="/Novel/"]` 有封面链接和带标题的链接；取有可见文字的同书链接作为标题与详情 URL，并按规范化 href 去重。 |
| 目录页封面 | `.Comic_Pic_List img` → `src`, `alt` | 列表页能解析到作品封面 URL；站点当前输出 `http://rs.sfacg.com/...`，本次没有单独请求图片，须由主代理按应用网络策略复核。 |
| 搜索结果 | `a[href*="/Novel/"]` → 文本、`href` | 搜索结果页对实测书名只返回一个作品链接。搜索页封面未验证，不依赖封面完成搜索。 |
| 详情页 | `h4.book-title` → 书名；`p.autor-name` → 作者；`p.introduce` → 简介 | `autor-name` 是站点当前拼写。三项均在匿名详情 HTML 中找到。 |
| 详情页封面 | 暂不配置 | 实测书籍详情的带标题图片指向 `defaultNew.jpg` 默认图，不能作为有效封面证据；目录页封面更可靠。 |
| 目录页 | `a[href^="/Novel/{{bookId}}/"]` → 章节名、相对 href | 页面位于 `/Novel/{{bookId}}/MainIndex/`；可在 `story-catalog` 容器内选，排除详情和 `/MainIndex/` 自身链接。样例目录有 1 条正文链接。 |
| 正文页 | `h1` → 章节标题；`#ChapterBody` → 正文 HTML/文本 | `#ChapterBody` 在样例正文页唯一，正文提取到连续中文内容。章节链接相对路径须以 `baseUrl` 解析。 |

下面是与当前 `RuleSourceDefinition.fromJson` 字段名一致的 v1 草稿。规则 URL 模板支持 `{{page}}`、`{{bookUrl}}`、`{{tocUrl}}`、`{{chapterUrl}}`，变量由引擎用 `Uri.encodeComponent` 替换；字段取值为 `text`、`html`、`attr`。列表封面未放入规则，因为实测 `img.src` 是 `http://rs.sfacg.com/...`，本轮没有验证它是否可在应用环境读取。目录 item 选 `.story-catalog .catalog-list li`，样例只实测到一章；主代理应以一部多章作品复核该父子选择器后再启用目录抓取。

```json
{
  "schema": "litetale-rule-source",
  "schemaVersion": 1,
  "source": {
    "id": "sfacg_public",
    "name": "SF轻小说（公开目录）",
    "baseUrl": "https://book.sfacg.com",
    "version": "2026-10",
    "charset": "utf-8"
  },
  "rules": {
    "discover": {
      "url": "https://book.sfacg.com/list/default.aspx?PageIndex={{page}}",
      "items": {
        "selector": "css:.Comic_Pic_List",
        "fields": {
          "title": { "selector": "css:img[alt]", "value": "attr", "attribute": "alt" },
          "detailUrl": { "selector": "css:a[href^='/Novel/']", "value": "attr", "attribute": "href" }
        }
      }
    },
    "detail": {
      "url": "{{bookUrl}}",
      "fields": {
        "title": { "selector": "css:h4.book-title", "value": "text" },
        "author": { "selector": "css:p.autor-name", "value": "text" },
        "description": { "selector": "css:p.introduce", "value": "text" },
        "catalogUrl": { "selector": "css:a[href*='/MainIndex/']", "value": "attr", "attribute": "href" }
      }
    },
    "catalog": {
      "url": "{{tocUrl}}",
      "items": {
        "selector": "css:.story-catalog .catalog-list li",
        "fields": {
          "title": { "selector": "css:a[href^='/Novel/']", "value": "text" },
          "url": { "selector": "css:a[href^='/Novel/']", "value": "attr", "attribute": "href" }
        }
      }
    },
    "content": {
      "url": "{{chapterUrl}}",
      "fields": {
        "content": { "selector": "css:#ChapterBody", "value": "html" }
      }
    }
  }
}
```

实测样例为《命运次元幻想》：

1. 搜索页返回作品链接 `https://book.sfacg.com/Novel/775264`。
2. [作品详情](https://book.sfacg.com/Novel/775264/)：200，67,175 bytes；书名、作者、简介及阅读入口可解析。
3. [目录页](https://book.sfacg.com/Novel/775264/MainIndex/)：200，18,621 bytes；`story-catalog` 中列出第一章链接。
4. [第一章正文](https://book.sfacg.com/Novel/775264/1029625/9724949/)：200，51,892 bytes；`#ChapterBody` 有章节正文，不是封面、首页或登录页。

独立目录页 [PageIndex=1](https://book.sfacg.com/list/default.aspx?PageIndex=1) 返回 200，20 个卡片；`.pagebar a` 包含带 `PageIndex=2` 的下一页地址，目录分页可跟随站点生成的 href。搜索结果分页和多章节作品的章节分页没有在本样例中验证；样例作品仅一章，实际接入时应再核验一部多章、且章节公开的作品。不能据此宣称 SF 全站章节均免登录或免费。

## 候选二：Wikisource（英文公共文学）

Wikisource 是 Wikimedia 的独立站点，适合补充可公开阅读的经典文学，**不是轻小说来源**。搜索、作品页和章节页均为服务端 HTML；作品详情本身列出指向独立章节 URL 的目录，不需要在整本正文中用 JS 翻页。

建议规则：

```text
baseUrl:   https://en.wikisource.org
searchUrl: https://en.wikisource.org/w/index.php?search={{formEncode(key)}}&title=Special%3ASearch&fulltext=1
```

`formEncode` 使用 UTF-8 `application/x-www-form-urlencoded` 规则（空格变 `+`）。搜索结果每页默认 20 条；实测“下一页” href 带 `limit=20&offset=20&profile=default&search=...`，建议直接跟随该 href，不要自行改写原查询。书籍章节目录不分页，按页面链接顺序读取。

| 页面 | CSS / 字段 | 备注 |
| --- | --- | --- |
| 搜索结果 | `li.mw-search-result`；标题与详情 URL：`.mw-search-result-heading a` | 实测 20 个结果；查询可命中多个版本，详情标题中的版次要保留，不能只按作品名合并。 |
| 作品详情 | `h1#firstHeading` → 书名；`#ws-author` → 作者 | 两项在样例作品页均各 1 个。 |
| 作品简介 | 无通用简介选择器 | 这类作品页是原书排版和目录，不是带简介的小说卡片；建议空值。 |
| 封面 | 无稳定封面字段 | 页面有前置插图，不等同封面；不要映射为封面。 |
| 章节目录 | `#mw-content-text .mw-parser-output a[href*="/Chapter_"]` → 章节标题、href | 实测作品页返回 12 个章链接。href 是完整独立页面链接，按源站顺序保留。 |
| 正文 | `#mw-content-text .mw-parser-output` → 正文 HTML/文本；`h1#firstHeading` → 章页标题 | 每章单独请求。样例第一章正文节点提取约 11,641 个字符。 |

匿名样例链路：

1. [搜索 Alice in Wonderland](https://en.wikisource.org/w/index.php?search=Alice+in+Wonderland&title=Special%3ASearch&fulltext=1)：200、UTF-8、81,386 bytes；搜索列表中有《Alice's Adventures in Wonderland (1866)》。
2. [作品详情及目录](https://en.wikisource.org/wiki/Alice%27s_Adventures_in_Wonderland_%281866%29)：200、UTF-8、128,092 bytes；`#ws-author` 为 Lewis Carroll，列出 12 章。
3. [第一章正文](https://en.wikisource.org/wiki/Alice%27s_Adventures_in_Wonderland_%281866%29/Chapter_1)：200、UTF-8、100,864 bytes；正文节点有连续英文文本。

此源可作为“公开文学”分类内置；UI 和源名称应明确标记英文/经典文学，不能展示成轻小说或中文小说替代品。作品页没有统一简介和封面，不影响章阅读，但主代理需确认当前源 schema 允许这两项为空。

### 中文维基文库补测与 v1 规则草稿

中文搜索实测地址为 [`https://zh.wikisource.org/w/index.php?search=%E7%BA%A2%E6%A5%BC%E6%A2%A6&title=Special%3ASearch&fulltext=1`](https://zh.wikisource.org/w/index.php?search=%E7%BA%A2%E6%A5%BC%E6%A2%A6&title=Special%3ASearch&fulltext=1)：200、UTF-8、80,660 bytes，`.mw-search-result-heading a` 命中 22 项，第一项为《紅樓夢》。作品页 [`紅樓夢`](https://zh.wikisource.org/wiki/%E7%B4%85%E6%A8%93%E5%A4%A2) 200、90,895 bytes，`h1#firstHeading` 为作品标题；章节链接有 120 个。官方 MediaWiki `action=parse` 结构响应中，这 120 个章节链接的父元素均为 `<li>`，href 路径含 `%E7%B4%85%E6%A8%93%E5%A4%A2/`。第一回 [`紅樓夢/第001回`](https://zh.wikisource.org/wiki/%E7%B4%85%E6%A8%93%E5%A4%A2/%E7%AC%AC001%E5%9B%9E) 200、87,887 bytes，`#mw-content-text .mw-parser-output` 有 8,242 字正文。三页 Python requests 探针均匿名且未发送 Cookie，但该库继承当前系统代理（测试环境 127.0.0.1:10808）；主代理随后在 Dart 直连中文维基文库时遇到约 10 秒超时。因此本文将中文维基规则标作“需要适当网络条件的额外导入规则”，不能以代理 200 声称直连网络普遍可用。

此样例的 `#ws-author` 不存在，报告与规则均留空作者；作品页也没有可靠封面/简介字段。下面是中文规则草稿，搜索词使用普通 UTF-8 percent encoding，由 v1 引擎自动编码；目录链接属性使用 HTML 中实际观察到的 URI 编码路径。目录 `li` 是实测的章节锚点父元素，但同页额外有 7 个无关列表项可能性尚未通过引擎端完整目录解析排除，字段筛选锚点按章节 URL 前缀；主代理需在实际 engine 上确认空字段/多余 `li` 处理后再发布。

```json
{
  "schema": "litetale-rule-source",
  "schemaVersion": 1,
  "source": {
    "id": "wikisource_zh",
    "name": "维基文库（中文公有领域）",
    "baseUrl": "https://zh.wikisource.org",
    "version": "2026-10",
    "charset": "utf-8"
  },
  "rules": {
    "search": {
      "url": "https://zh.wikisource.org/w/index.php?search={{query}}&title=Special%3ASearch&fulltext=1",
      "items": {
        "selector": "css:li.mw-search-result",
        "fields": {
          "title": { "selector": "css:.mw-search-result-heading a", "value": "text" },
          "detailUrl": { "selector": "css:.mw-search-result-heading a", "value": "attr", "attribute": "href" }
        }
      }
    },
    "detail": {
      "url": "{{bookUrl}}",
      "fields": {
        "title": { "selector": "css:h1#firstHeading", "value": "text" }
      }
    },
    "catalog": {
      "url": "{{tocUrl}}",
      "items": {
        "selector": "css:#mw-content-text .mw-parser-output li",
        "fields": {
          "title": { "selector": "css:a[href*='%E7%B4%85%E6%A8%93%E5%A4%A2/']", "value": "text" },
          "url": { "selector": "css:a[href*='%E7%B4%85%E6%A8%93%E5%A4%A2/']", "value": "attr", "attribute": "href" }
        }
      }
    },
    "content": {
      "url": "{{chapterUrl}}",
      "fields": {
        "content": { "selector": "css:#mw-content-text .mw-parser-output", "value": "html" }
      }
    }
  }
}
```

英语版 Alice 样例与中文维基文库使用同一个 Wikimedia/Wikisource 后端家族，按独立性只计一个来源。若要默认展示中文用户可读内容，优先给上面的 `wikisource_zh` 规则；英文页面可作为同一来源的可选语言配置，不计为第三个独立候选。

## 补充核验：Project Gutenberg

[官方搜索](https://www.gutenberg.org/ebooks/search/?query=Alice+in+Wonderland)、[书目页](https://www.gutenberg.org/ebooks/11)和[整本 HTML](https://www.gutenberg.org/files/11/11-h/11-h.htm)匿名均为 200、UTF-8。可复现选择器为搜索卡片 `.booklink`、标题 `.booklink .title`、详情 `h1#book_title`、作者 `#bibrec a[href*="/ebooks/author/"]`、详情封面 `#cover img`，正文有 12 个 `.chapter` 和 `.chapter h2`。但章节是同一个 HTML 内的区块，TOC 锚点为 `#chap01`…`#chap12`，没有独立章节 URL；若规则引擎尚不支持章节区块按目录索引映射，就先不要把它作为逐章书源上架。该搜索样例未观察到下一页链接，结果分页方式留待复核。

## 候选四：读书之家（中文古典作品/电子书站）

[站点首页](https://www.dushuzhijia.com/)标题为“读书之家 - 免费电子书|古诗词大全在线读|中文图书搜索引擎”。它与现有文库8、轻书架、轻小说百科及 SF、Wikisource 使用不同站点域名和页面结构；这里只确认了域名/服务独立，不推断站点所有权。分类属于中文古典作品/电子书，不是轻小说。首页的 `.search-form` 表单 action 为 `/searchbook`，输入名 `wd`，GET 查询无需 JavaScript。首页有登录/注册入口，但下列搜索、详情、目录和正文响应均匿名直连成功，没有登录门槛或挑战页。

### 匿名直连链路与选择器

探针用 `urllib.request.ProxyHandler({})` 禁用环境代理，每个 GET 超时 10 秒，无 Cookie。父代理授权后只对搜索和详情页各额外重取一次，以保留祖先结构；没有重复整条链路。

1. [首页](https://www.dushuzhijia.com/)：200、UTF-8；搜索表单确认 `GET /searchbook?wd=...`。
2. [搜索“红楼梦”](https://www.dushuzhijia.com/searchbook?wd=%E7%BA%A2%E6%A5%BC%E6%A2%A6)：200、UTF-8、29,780 bytes。`.book-list` 下返回 6 个作品卡片；每卡有一个空图像锚点和一个非空标题锚点。非空标题锚点的实测祖先链为 `li.book-card > div.book-card__info > h3.book-card__title > a`，因此可直接选择标题锚点，过滤 `.book-card__img` 中的空图链接；样例《红楼梦》链接为 `/showbook/efjffjfe`。
3. [《红楼梦》详情兼目录页](https://www.dushuzhijia.com/showbook/efjffjfe)：200、UTF-8、221,616 bytes；`.book-title h1` 唯一且文本为“红楼梦”。详情页自身包含目录；`.book-index` 有 120 个 `dt` 和 120 个 `dd`，章名锚点在 `dt`，章节试读/阅读链接在 `dd`。目录只抓 `dt` 的直系章节锚点，可以排除预览链接；该页作为目录 URL，不需要跨域或跳转。
4. [第一回正文第一页](https://www.dushuzhijia.com/showbook/efjffjfe/1)：200、UTF-8、23,587 bytes；`.book-content` 唯一，正文抽取 2,020 字符。该章分为 3 个正文页，站点实际页面链接给出 `?pageNo=2&pageSize=2000`、`?pageNo=3&pageSize=2000`。对这两个实际链接分别直连 GET：pageNo=2 为 200、4,722 字符，pageNo=3 为 200、1,240 字符，正文摘要哈希不同；第二页“下一页”锚点 href 指向 pageNo=3，第三页不再有“下一页”。试加 `pageSize=10000` 仍只返回第一页 2,020 字符，不能用扩大参数绕过分页。

| 阶段 | 可复现 selector / 值 | 本轮实测 |
| --- | --- | --- |
| 搜索列表项 | `.book-list > li.book-card > .book-card__info > h3.book-card__title > a[href^="/showbook/"]` | 搜索页实测 6 项，均为非空标题锚点；封面链接被排除。字段 title 用 `css::scope` / `text`，detailUrl 用 `css::scope` / `attr href`。 |
| 详情标题 | `.book-title h1` | 详情页唯一，值“红楼梦”。 |
| 详情作者/简介/封面 | 暂不配置 | 页面可见作者与简介文字，但本轮没有保留足以确认精确数据单元的稳定 CSS 结构；封面 URL 也没有做独立 HTTP 核验。字段可缺省，避免错误映射。 |
| 目录 | `.book-index dl > dt > a[href^="/showbook/"]` | 详情页样本中 `dt` 120 个；抽取 `css::scope` text 与 `css::scope` attr `href`。`dd` 中另有章节试读链接，不能选整个 `.book-index a`。 |
| 正文 | `.book-content` | 正文页唯一；必须跟随正文分页才能读全章。 |
| 正文下一页 | `.page-container.flickr a`，属性 `href`，文本精确匹配 `下一页` | pageNo=1 指向 2，pageNo=2 指向 3，pageNo=3 无匹配。这些锚点没有可区分的 class、rel 或 aria-label；由主代理计划新增的 `RuleField.matchText` 才能在纯 CSS 选择结果中精确选下一页并在末页停止。当前规则字段模型尚未包含该属性，以下 JSON 需等主代理扩展后再 `fromJson`/引擎验证。 |

下面的规则草稿覆盖真实搜索、详情、目录和正文分页。空作者/简介/封面字段留缺省；详情的目录 URL 与详情 URL 相同，适配器在 `catalogUrl` 为空时会回退到详情 URL。`pagination.next.matchText` 是主代理正在加入的 v1 规则字段，按页面观察到的可见文本精确值“下一页”填写；主代理需将此草稿通过新 schema 并实际跑完整章，不能把单独 `.book-content` 第一段作为通过。

```json
{
  "schema": "litetale-rule-source",
  "schemaVersion": 1,
  "source": {
    "id": "dushuzhijia_classics",
    "name": "读书之家（古典作品）",
    "baseUrl": "https://www.dushuzhijia.com",
    "version": "2026-10",
    "charset": "utf-8"
  },
  "rules": {
    "search": {
      "url": "https://www.dushuzhijia.com/searchbook?wd={{query}}",
      "items": {
        "selector": "css:.book-list > li.book-card > .book-card__info > h3.book-card__title > a[href^='/showbook/']",
        "fields": {
          "title": { "selector": "css::scope", "value": "text" },
          "detailUrl": { "selector": "css::scope", "value": "attr", "attribute": "href" }
        }
      }
    },
    "detail": {
      "url": "{{bookUrl}}",
      "fields": {
        "title": { "selector": "css:.book-title h1", "value": "text" }
      }
    },
    "catalog": {
      "url": "{{tocUrl}}",
      "items": {
        "selector": "css:.book-index dl > dt > a[href^='/showbook/']",
        "fields": {
          "title": { "selector": "css::scope", "value": "text" },
          "url": { "selector": "css::scope", "value": "attr", "attribute": "href" }
        }
      }
    },
    "content": {
      "url": "{{chapterUrl}}",
      "fields": {
        "content": { "selector": "css:.book-content", "value": "html" }
      },
      "pagination": {
        "next": {
          "selector": "css:.page-container.flickr a",
          "value": "attr",
          "attribute": "href",
          "matchText": "下一页"
        }
      }
    }
  }
}
```

搜索分页、详情作者/简介/封面精确选择器、其他长章分页边界尚未验证。首页和内容页包含站方脚本，但本规则仅读取服务端 HTML，不执行 JavaScript。书籍样例是古典文学，不能作为轻小说展示。

## 未通过候选与桥复核

**轻之文库（linovel.net）本轮不计入通过数。** 官方 [关于页](https://www.linovel.net/page/about)表明它是自有轻小说平台，网页搜索缓存曾显示公开目录/作品资料；但当前匿名探针从本网络环境访问时，目录 `/cat/-1.html` TLS 握手超时，作品详情 `/book/100818.html` 与章节 `/book/100818/6176.html` 各自读取超时（每次 8 秒）。因此没有把缓存页或首页结果写成正文通过，也没有重复轰击失败端点。这只记录本次网络实测，不推断其他地区可用性。

- 本轮其他候选的实际失败/排除结果：`https://99csw.com/` 与 `https://read.99csw.com/book/2210/` 直连分别返回 403；`https://www.kanunu8.com/` 连接被远端重置；`https://ctext.org/` 首页 200，但中文《西游记》样例页正文响应为“Checking the security of your connection...”安全挑战，故不计通过；`https://www.shicimingju.com/` 当前首页 200，但标题和主体已变成赌博推广页，作为疑似劫持/失效站排除。各失败端点均未重复请求。
### 桥复核

- 实测通过：SF 站点链路由主代理在实际 Dart 引擎走通（可导入路径为 `book.sfacg.com` 目录发现 → 详情 → 目录 → 正文）；读书之家本轮匿名直连完成搜索 → 详情/目录 → 正文 pageNo 1/2/3 网络探针，分页选择器 JSON 依赖主代理的 `matchText` 扩展，最终完整章引擎验收仍待主代理；中文维基文库与英文 Wikisource 的页面链路由继承系统代理的 Python 探针可达，但中文维基文库 Dart 直连约 10 秒超时，只能作为网络条件适合时的额外规则；Project Gutenberg 搜索 → 书目详情 → 整本 HTML，非独立章页书源。
- 规则 schema、变量替换、同源约束与字段类型已经对照 `lib/sources/rules/rule_source_definition.dart` / `rule_source_engine.dart`。HTML 字段取值只支持 `text`、`html`、`attr`；引擎给 URL token 自动调用 `Uri.encodeComponent`。HTML parser 不实现 `:has()`，草稿不使用它。SF 目录和 W-source `<li>` 草稿还需要 engine 实测 selector 的父子范围以及章节缺失列表项的行为；当前文档没有把未跑过的 v1 JSON 标成“已导入验证”。
- 可复现选择器与有限匿名响应摘要保存在 [`build/optimization-2026-10/source-probes/`](../build/optimization-2026-10/source-probes/)；读书之家新增 `dushuzhijia_direct_{home,search,detail,chapter1}.json`、`dushuzhijia_structure_recheck.json`、`dushuzhijia_pagination_direct.json`、`dushuzhijia_pagesize_probe.json`，相应 `probe_dushuzhijia_*.py` 脚本都检查证据文件存在后拒绝重请求。分页 JSON 仅保留状态、字符长度、哈希、少量链接属性；原始整页响应和 Cookie 均未保存。Wikisource 中文证据文件为 `zhwikisource_probe_results.json`、`zhwikisource_result_probe.json`、`zhwikisource_chapter_probe.json`、`zhwikisource_parse_structure.json`；初次探针曾落到《后红楼梦》第01回，明确排除，随后验证了实际《紅樓夢》及第一回。Python requests 默认继承系统代理，所有相关 GET 8 秒超时；主代理补测的 Dart 直连仍约 10 秒超时。
- 本次没有运行应用、导入书源 UI、设备、账号或支付测试；没有改应用代码。
- 主代理接入前需复核：SF 按 `{{page}}` 逐页发现并本机标题过滤是否在 UI 落实；`img[alt]` 与 `.story-catalog .catalog-list li` 对 SF 列表/多章目录的运行时抽取；Wikisource 的 `<li>` item selector 是否会遇到没有匹配章链接的其他列表项；Wikisource 中文样例作者/简介/封面缺失时的详情 UI；以及 SF 其他章节 VIP/登录边界。SF 站端搜索需自定义 `%uXXXX` 与跨域调用，当前 v1 不可用。Project Gutenberg 只有在正文分章映射被实现并单独验收后再纳入。
- 失败或未测：99csw/kanunu/ctext/shicimingju 如上；linovel 三个匿名 URL 均超时，不重试；SF 多章作品、章节分页、搜索分页、VIP 边界未测；读书之家搜索分页和其他长章/分页边界未测，author/description/cover 未配，最终完整章规则待主代理新 `matchText` 字段及 Dart 引擎实时验收；Wikisource 中文目录虽有 120 链接，但没有在 LiteTale engine 导入/抓取整套目录且 Dart 直连超时；SF 列表封面 URL 图片请求未测；Project Gutenberg 独立章页未建立。
