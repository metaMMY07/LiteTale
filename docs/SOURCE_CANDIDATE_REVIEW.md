# 轻小说书源候选审查：轻小说百科（LNovel.tw）

审查时间：2026-09-21（UTC 2026-09-21T12:23:33 起）  
审查范围：公开网页的发现、详情、目录、正文和图片请求；没有登录、验证码、付费内容或用户账号。没有做视觉验收，也没有构建、运行设备或修改生产代码。

## 结论

`轻小说百科`（`https://lnovel.tw`）可以作为当前候选源接入。已用公开页面完成一条真实链路：书库发现页 → 书籍详情 → 章节目录 → 第一章正文，并另外验证了插画章节和图片资源。

需要在接入说明中保留一个 P1 限制：规则声明的搜索请求
`/books?page=1&q%5Bname_cont%5D=<关键词>` 当前虽然返回 HTTP 200，却没有按关键词过滤。对 `義妹生活` 和不存在的 `zzzz-no-such-title-9f4e` 两次请求返回相同的 72 本默认书单和相同 SHA-256。当前可以把 `/books` 当作公开发现页，或在 adapter 侧做有限的结果过滤；不能把该搜索参数当作已经验证有效的站端搜索。

## 真实请求链路

测试书籍为「一週一次買同學的那些事～兩個人的時間，藉口的五千元～」，书籍 ID `3638`。

| 阶段 | 请求 | 结果 | 解析证据 |
| --- | --- | --- | --- |
| 发现 | `https://lnovel.tw/books?page=1` | `200`, 37,779 bytes；公开书库包含 `/books-3638` | `a[href^="/books-"]`，72 个书籍链接 |
| 详情 | `https://lnovel.tw/books-3638` | `200`, 49,698 bytes | `h1` 书名；`.text-body-tertiary` 作者/元数据；139 个 `a[href^="/chapters-"]` |
| 目录 | 详情页内的 `https://lnovel.tw/chapters-138730` 等 | 详情页实际列出 139 个章节/卷链接 | `.accordion-item a`；首个卷/章链接为 `/chapters-138730` |
| 正文 | `https://lnovel.tw/chapters-138730` | `200`, 40,370 bytes；页面正文有可读中文文本 | 规则 `class.card-body.0@html##{{title}}` 对应首个 `.card-body` |
| 插画章节 | `https://lnovel.tw/chapters-138746` | `200`, 28,892 bytes；首个正文卡含 18 张插画 | `.card-body` 首项，图片 `src` 为 `/uploads/...` 相对路径 |

请求元数据、响应摘要和 SHA-256 保存在 [`build/expressive-sources/candidate/lnovel-chain-summary.json`](../build/expressive-sources/candidate/lnovel-chain-summary.json)。原始公开 HTML 保存在同目录的 `lnovel-search-rule.html`、`lnovel-search-nonsense.html`、`lnovel-detail.html`、`lnovel-content.html` 和 `lnovel-illustration.html`。

封面也能直接取得：

`https://lnovel.tw/uploads/https/xs.idmzj.com/img/webpic/28/yzyc1004l.jpg.small.webp` 返回 `200 image/webp`，8,352 bytes，文件签名 `RIFF....WEBP`。插画第一张
`https://lnovel.tw/uploads/https/xs.idmzj.com/img/1039/12/e024bd8302d59bd35abab6dab3c9ed15.jpg.original.webp` 返回 `200 image/webp`，49,988 bytes。两次请求都使用公开页面 Referer，没有凭据。

## 与本地规则的对应关系

候选来自本地已下载的 [`build/expressive-sources/light-novel.json`](../build/expressive-sources/light-novel.json) 第 2 条（索引 1），上游仓库和订阅地址是 [MajoSissi/legado-source](https://github.com/MajoSissi/legado-source) 及其 [light-novel.json](https://raw.githubusercontent.com/MajoSissi/legado-source/main/source/light-novel.json)。该条目的关键规则为：

- `bookSourceUrl`: `https://lnovel.tw`
- `searchUrl`: `/books?page={{page}}&q%5Bname_cont%5D={{key}}`
- 详情名：`h1@text`
- 详情作者：`.text-body-tertiary.0@text`
- 目录：`.accordion-item@a`，章节名取 `text`，链接取 `href`
- 正文：`class.card-body.0@html##{{title}}`

站点目前返回的书籍、章节和图片链接都是相对路径，adapter 应统一用 `https://lnovel.tw` 做 URL join。书籍详情链接形如 `/books-{id}`，章节链接形如 `/chapters-{id}`；测试数据验证了这两个 ID 空间可以串联。

## 接入边界和建议

书源 ID 建议使用稳定前缀（例如 `lnv:3638`），这样历史、缓存和图片请求可以区分 LNovel 与现有 Wenku8。LNovel 图片来自自身 `/uploads/https/...` 代理路径；本次探针显示普通 HTTP GET 已返回 WebP，adapter 不需要把原始 `xs.idmzj.com` 域名暴露给图片组件。

搜索应明确标记为待修复项：站端表单确实存在 `input[name="q[name_cont]"]`，但公开请求对真实关键词和随机不存在关键词给出相同响应（SHA-256 均为 `e17339ee38356917194a7daa9fcc35995ea4fffa0304e153addafcb261f8d545`）。如果产品需要严格的关键词搜索，adapter 应先做发现页抓取并在本地过滤，或以后重新验证站点的搜索实现；不应静默宣称搜索已通过。

本次证据只证明 2026-09-21 的公开页面行为。页面结构、可见章节和图片代理可能随站点变化；后续集成测试应至少固定检查详情名、目录非空、正文文本非空、插画页图片 URL 可解析以及一张图片返回 `image/*`。
