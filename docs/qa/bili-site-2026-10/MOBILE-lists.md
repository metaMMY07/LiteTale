# 哔哩轻小说移动榜单与文库 DOM 复核

日期：2026-10-14  
工作目录：`D:/Projects/LiteTale`  
范围：用匿名 Android Chrome 124 UA 检查移动月点击榜、实际“文库”入口及榜单总览。未访问主页、详情、搜索、目录或 canonical `www.linovelib.com`，也未操作浏览器、模拟器或账号。

## 页面证据与映射

| 页面 | 实测结果 | 适配证据 |
| --- | --- | --- |
| `https://www.bilinovel.net/top/monthvisit/1.html` | HTTP 200，513.6 ms，57,142 B，UTF-8，标题“月点击榜-轻小说排行榜_哔哩轻小说”；同 URL，无重定向 | 移动榜单根为 `.page.page-toplist`。排行类型容器 `#rankNav.module-rank-nav`，观测到 12 个 `a.rank-btn-tag` / `.rank-list`。榜单主体 `div.module-rank-booklist > ol#list_content.jsBooks`，其中有 50 个 `li.book-li`；书卡为 `li.book-li > a.book-layout`。排名在 `.book-cover > .top-number`，封面为 `.book-cover > img.lazyload[data-src]`，标题为 `.book-cell > h4.book-title`，简介为 `.book-cell > .book-intro`，作者为 `.book-cell .book-meta .book-meta-l .book-author`。首卡 href `/novel/2013.html`。不要只用全页 `li.book-li`：同页导航/筛选也包含该类，限定 `#list_content.jsBooks`。桌面 `.rank_d_list` 为 0。 |
| `https://www.bilinovel.net/wenku/`（从榜单页 `nav.guide-nav > a.guide-nav-a` 的“文库”链接取得） | HTTP 200，567.9 ms，67,344 B，UTF-8，标题“轻小说文库_哔哩轻小说”；同 URL，无重定向 | 实际文库列表容器 `div.page.page-category-detail > div.content > div.module.module-merge > ol.book-ol.book-ol-normal.cover-mode`，有 30 个 `li.book-li > a.book-layout`。链接祖先路径已在响应中记录；常见卡片类包括 `.book-cover`、`.book-title`、`.book-desc`、`.book-meta`、`.book-author`。分页是 `div#pagelink.pagelink > a`：第 1 页 href `/wenku/lastupdate_0_0_0_0_0_0_0_1_0.html`（`.first`），第 2 页为 `..._2_0.html`，第 3 页为 `..._3_0.html`，末页文字“180”、href `..._180_0.html`（`.last`）。这些路径来自实际响应；本次只读取了入口页，没有再请求页码链接。 |
| `https://www.bilinovel.net/top.html`（来自月榜页实测导航） | HTTP 200，704.7 ms，40,015 B，UTF-8，标题“轻小说文库排行榜_哔哩轻小说”；同 URL，无重定向 | `nav.guide-nav` 确认导航项“首页” `/`、“圈子” `/alltopics`、“排行榜” `/top.html`、“文库” `/wenku/`、“完本” `/topfull/postdate/1.html`、“账户” `/user.php`。榜单总览实际给出“鲜花榜” `/top/monthflower/1.html`、“点击榜” `/top/monthvisit/1.html`、“推荐榜” `/top/monthvote/1.html`、“收藏榜” `/top/goodnum/1.html`、“新书榜” `/top/newhot/1.html`、“完本榜” `/topfull/weekvisit/1.html`。这是总览中实际观察到的链接，不代表已测全部榜型。 |

月榜响应只记录到当前榜型页签 `a.rank-btn-tag.active[href="/top/monthvisit/1.html"]`；未发现可报告的月榜页码锚点。`#list_content` 有 50 条当前排行卡，响应摘要还记录一个 `.loading-animation` 类，但它相对于列表的位置以及是否代表“加载更多”没有保存或验证。不能把文库页的页码链接当作月榜分页，也不能推断移动榜单支持无限加载。

文库入口页的摘要记录 `.search-filter`、`.category-detail-orders`、`.jsFilter`、`#asideFilter`、`#filters` 等筛选界面节点。其出版社选项链接及 slug 未从保存的响应摘要中提取，也没有请求单个出版社分类页面；因此本报告不确认或新增任何移动版出版社 slug。`/wenku/` 的真实页码路径只用于文库总列表分页。

## 请求日志与预算

最多 3 次匿名 GET，单次超时 15 秒，响应最多读取 2 MiB；使用 `build/bili-site-2026-10/android-browser-compat.json` 中的精确 Chrome 124 UA，`urllib.ProxyHandler({})` 直连，禁用自动重定向，没有 Cookie header、重试或挑战处理。累计 3/3 GET：

| 次数 | URL | 状态 | 耗时 | 大小 / charset | 结果 |
| ---: | --- | ---: | ---: | --- | --- |
| 1 | `https://www.bilinovel.net/top/monthvisit/1.html` | 200 | 513.6 ms | 57,142 B / UTF-8 | 月榜书卡、当前榜型导航与文库入口。 |
| 2 | `https://www.bilinovel.net/wenku/` | 200 | 567.9 ms | 67,344 B / UTF-8 | 文库首页列表及 1–180 页的实际分页 href。 |
| 3 | `https://www.bilinovel.net/top.html` | 200 | 704.7 ms | 40,015 B / UTF-8 | 榜单总览中的六个实际榜型入口。 |

三个响应均为站点原域 2xx HTML，未见挑战标记；每次自动重定向数均为 0，Cookie header 未发送。请求记录和精简结构位于 [`mobile-lists`](../../../build/bili-site-2026-10/mobile-lists/)；榜单卡片 fixture [`monthvisit-mobile-minimal.html`](../../../build/bili-site-2026-10/mobile-lists/monthvisit-mobile-minimal.html) 不含章节正文。

## 桥复核

- UA 对照 [`android-browser-compat.json`](../../../build/bili-site-2026-10/android-browser-compat.json)，本轮没有使用代理或 Cookie。
- 阅读 [`MOBILE-probe.md`](MOBILE-probe.md)、[`WEBSITE-probe.md`](WEBSITE-probe.md) 与 [`SITE-adapter.md`](SITE-adapter.md)，确认移动站点与桌面 HTML 是两种结构；本轮只补榜单和文库列表证据。
- 读取 `build/bili-site-2026-10/mobile-lists/mobile-lists-summary.json`、榜单最小 fixture 和第三次请求摘要；没有修改生产源码、共享测试、模拟器或浏览器。

## 未测与失败

- 请求预算已用完。第三次请求在后续 steering 到达前已用于实测 `/top.html`；未请求 `/wenku/` 内任一出版社分类链接。出版社 slug 和移动出版社列表结构仍未核验，适配器不应据此新增路径。
- 未保存完整月榜 HTML，因此无法复核 `#list_content` 后的兄弟节点、其 data 属性或 onclick/onscroll 方法；`.loading-animation` 的位置和作用未测。不能据此宣称榜单有加载更多或已支持页码分页。
- 未请求月榜第 2 页、文库第 2 页或 180 页；页码 href 的存在是响应证据，后续页面响应、页码边界及分页数据连续性未测。
- 本轮没有读取正文、静态 JS、账号状态或挑战页面，也没有重试或绕过。
