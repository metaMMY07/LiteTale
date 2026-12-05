# 哔哩轻小说站点 HTML 直连探测

日期：2026-10-13  
工作目录：D:/Projects/LiteTale  
目标：只读比较用户给出的 www.bilinovel.net 页面与当前 BiliApiSource，不重复请求旧 lnovel.animes.garden API。

## 结论

用户提供的榜单地址和首页都实际跳转到 www.linovelib.com。排行榜是普通 HTML，月点击榜第 1 页返回 HTTP 200、97,291 字节、UTF-8，检测到 30 个 div.rank_d_list 书目卡片；详情页也能匿名直接读取，/novel/4649.html 返回 HTTP 200、34,218 字节、UTF-8。没有遇到或绕过验证码、挑战页或可见验证。

首页和榜单页的确存在站端搜索表单，表单为 POST https://www.linovelib.com/S6/，唯一命名输入字段是 searchkey。但两次匿名 POST searchkey=seabed 都返回 HTTP 200、零字节、无重定向；所以本次确认了站端表单和提交位置，未确认搜索结果页是否可用，也没有得到 seabed 的书号。不能将旧适配器“只在当前榜单页筛标题”说成站端搜索，也不能将本站端查询写成已通过。

详情页样本 /novel/4649.html 显示 5 个分卷及“共 84 章”，并有“小说目录”链接 /novel/4649/catalog。详情页中的 .book-vol-chapter 只列分卷链接，没有章节锚点。证据支持适配器可以用一次作品详情读取元数据/卷结构，再跟进一次整本目录页；它不能证明目录页实际 DOM 或请求表现，因为本次预算内没有抓取该目录页。已观察到的卷入口为 vol_332055、vol_316207、vol_296467、vol_274116、vol_333411。旧 API 探测记录中 nid=4649、vid=274116 与详情页的 /novel/4649/vol_274116.html 数字一致。

网站首页上的作品/最新章链接使用 /novel/{nid}.html、/novel/{nid}/{cid}.html，例如 /novel/5428.html 和 /novel/5428/341381.html。现有应用 ID bili:{nid}:{cid} 与此格式上逐项对应；但本次没有从完整目录页取出同一章节并和既有 ID 交叉核验，故不宣称章节 ID 端到端一致。保留 bili 身份有较强格式依据，具体历史书架/阅读记录兼容仍需主代理验证。

## 页面证据与可用选择器

| 页面 | 实测结果 | HTML 证据 |
| --- | --- | --- |
| 用户给出的月点击榜 | https://www.bilinovel.net/top/monthvisit/1.html → 302 → https://www.linovelib.com/top/monthvisit/1.html → 200；最终页 97,291 B，text/html; charset=UTF-8，代表链耗时约 4.86 s | 标题 月点击榜_哔哩轻小说；30 个 div.rank_d_list；书名 div.rank_d_b_name > a；作者/分类 div.rank_d_b_cate；简介 div.rank_d_book_intro；目录快捷链接 div.rank_d_book_manage a。详情链接形如 /novel/2013.html，快捷目录链接形如 /novel/2013/catalog。 |
| 首页 | https://www.bilinovel.net/ → 302 → https://www.linovelib.com/ → 200；最终页 76,718 B，UTF-8，代表链耗时约 3.06 s | 标题 哔哩轻小说_日本动漫轻小说在线阅读；首页卡片 div.index_tpic_info。例：书籍 /novel/5428.html，最新章 /novel/5428/341381.html。 |
| 站端表单 | 两个页面的表单一致 | form action=https://www.linovelib.com/S6/，method=post；input#searchkey[name=searchkey][type=text][placeholder=请输入关键词搜索]；另一个无 name 的 submit input。没有观察到其它隐藏字段。 |
| 搜索提交 | 两次 POST 均为 HTTP 200、text/html; charset=UTF-8、零字节、无 Location、无标题/结果锚点 | searchkey=seabed。一次无 cookie 提交；一次先匿名 GET 首页再以同一 cookie jar 提交，首页未设置 cookie。两次都没有可见验证标记。无结果卡片、无 nid。 |
| 作品详情样本 | https://www.linovelib.com/novel/4649.html → HTTP 200，628.5 ms，34,218 B，UTF-8 | 页面标题 玩乐关系_葵关南作品_富士见文库_哔哩轻小说；h1.book-name 书名；div.book-html-box 总详情容器；div.book-info；div.book-vol-chapter 分卷导航；h3.h3-vol.book-label 分卷标题。页面中有“小说目录”锚点 /novel/4649/catalog；显示五卷、84 章。 |
| 整本目录 | 未请求 | 详情页自身没有 /novel/4649/{cid}.html 章节锚点。目录页的选择器、目录页分页方式、完整章数与章节链接未测。 |
| 分页 | 未请求下一页 | 捕获的榜单锚点摘要中仅确认月点击榜当前页 active 链接 .../top/monthvisit/1.html；没有观测到可确认的第 2 页链接。分页控件/下页 URL 未测。 |

最小片段在 [probe 目录](../../../build/bili-site-2026-10/probe/)：rank-monthvisit-minimal.html（30 个书名卡片与详情/目录链接）、home-minimal.html（首页卡片及最新章 ID 示例）、detail-volumes-4649-minimal.html（详情页卷导航，不含章节正文）。没有保存搜索页、章节正文或整页 HTML。

## 对 LiteTale 的实现判断

当前 [bili_api_source.dart](../../../lib/sources/bili_api_source.dart) 的 discover() 读取周点击 API；search() 调用 listPage(page) 后只匹配该榜单页标题；detail() 先取作品 JSON，再对所有卷 API 并发扇出最多 3 个请求。它解释了当前搜索结果范围只限一页，以及详情需等待卷请求汇总。

可实现的 HTML 适配路径是：用本站表单位置尝试站端搜索（但在搜索结果链路实测成功前不要宣布 seabed 已支持）；首页/榜单解析直接用卡片选择器和页面真实详情 URL；详情页只取一次，复用其元数据和分卷链接；再请求其明确提供的 /novel/{nid}/catalog 获取整本章节目录。最后一步是基于详情页入口的直接站点适配建议，目录页尚未实测；不应把五个 vol_* 链接各当成一次 JSON 目录请求。旧 ID 可以继续序列化为 bili:{nid}:{cid}，但须在主代理得到目录 HTML 后核对章节链接的第二个数字与现有章节 ID 完全相同。

source_api.dart 中 sourceUsesCatalogSearch(SourceId.bili) 为真；这与当前实现按单页筛选一致。若新适配器的搜索通过站端 POST 返回完整结果，需调整它的搜索契约与 UI 状态；若 POST 仍为空，应明确报错，不能悄悄降级成周榜页内搜索并显示“全站搜索”结果。

## 请求预算

全部为匿名普通 HTTP 请求。每个 HTTP 调用的客户端超时上限 15 秒，每响应最多读取 2 MiB，HTTP 调用总上限 10 次（重定向的每一跳都计入）。实际正好 10 次，最大已读响应为 97,291 B。详细逐次记录见 [request-log.json](../../../build/bili-site-2026-10/probe/request-log.json)。

| 次数 | 请求 | 结果 |
| ---: | --- | --- |
| 1–2 | 用户提供榜单地址及最终站点地址 | 302 → 200；第一次探测的终端输出发生 UTF-8 写入异常，未保存这次单独计时；成功重复探测证实目标与状态。 |
| 3–4 | 同榜单地址重复有界读取 | 302（约 3.69 s）→ 200（约 1.17 s，97,291 B，UTF-8）。 |
| 5–6 | 原域首页及最终站点首页 | 302（约 1.00 s）→ 200（约 2.05 s，76,718 B，UTF-8）。 |
| 7 | /S6/ POST searchkey=seabed | 200，约 0.79 s，0 B。 |
| 8–9 | 匿名 GET 首页后再次 /S6/ POST | 首页 200，约 0.96 s，76,718 B，无 Set-Cookie；POST 200，约 0.59 s，0 B。 |
| 10 | /novel/4649.html | 200，约 0.63 s，34,218 B，UTF-8。 |

所有已读取页面都没有匹配到常见验证码/安全验证文案或可见挑战表单。没有跟随 challenge、运行页面脚本、访问验证码、尝试凭据或执行任何验证绕过。只依据公开页面内普通表单发起 POST。

## 桥复核

本次实际读取：

- lib/sources/bili_api_source.dart：核对榜单页过滤、作品详情卷级 API 扇出、bili:<nid> 与 bili:<nid>:<cid> 编码。当前 detail() 每个作品卷请求 /api/bili/novel/$nid/vol/{vid}，最多 3 并发。
- lib/sources/source_api.dart：核对 sourceUsesCatalogSearch(SourceId.bili) 和来源搜索路由。
- docs/qa/optimization-2026-10/BILI-API-probe.md、BILI-adapter.md、BILI-upstream-parser-review.md：了解旧 API 结构、既有 ID/卷样本及解析复核边界；没有发出任何旧 API 请求。
- 实际页面：榜单 https://www.bilinovel.net/top/monthvisit/1.html 与最终地址 https://www.linovelib.com/top/monthvisit/1.html；首页及最终地址 https://www.bilinovel.net/、https://www.linovelib.com/；表单目标 https://www.linovelib.com/S6/；作品详情 https://www.linovelib.com/novel/4649.html。

失败与未测：seabed 两次表单提交均返回空响应，故没有搜索结果/NID；未请求 /novel/4649/catalog，完整章目录、目录分页与同章 ID 对照都未测；未请求任一章节页或读取正文；未读取站点静态 JS；未请求榜单第 2 页。第一次榜单抓取完成但终端 Unicode 输出异常，重复读取后获得了可保存的页面证据，错误请求仍纳入 10 次预算。所有结论均按实际观测表述，没有把未测标为通过。
