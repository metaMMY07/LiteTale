# BiliSiteSource 适配器与站点复核

日期：2026-10-13  
工作目录：`D:/Projects/LiteTale`  
范围：新增独立 HTML `BookSource`，保留历史 `BiliApiSource` 文件及既有 `bili:` 编号；只做离线验证，不访问旧 `lnovel.animes.garden` API。

## 实现结果

新建 [bili_site_source.dart](../../../lib/sources/bili_site_source.dart)。`BiliSiteSource` 的 `id` 为 `SourceId.bili`，书籍编号仍为 `bili:<nid>`，章节编号仍为 `bili:<nid>:<cid>`，卷编号为 `bili:<nid>:vol:<vid>`。`detail()` 并行读取作品详情 `/novel/{nid}.html` 和整本目录 `/novel/{nid}/catalog`，最多发出两次页面 GET；不逐卷请求。目录解析按 `#volume-list > .volume` 的 DOM 顺序读取 `h2.v-line` 和 `ul.chapter-list a[href]`，校验卷、章节都属于当前作品，并按链接第二个数字生成旧章节 ID。

搜索只调用构造时必需的 `searcher(keyword, page)`，不抓榜单也不在榜单里过滤。作者搜索明确抛 `UnsupportedError`。章节加载只调用必需的 `chapterLoader(bookId, chapterId)`，并在回调前验证 `bili:<nid>:<cid>` 与书籍归属；浏览器搜索及章节正文解析由主代理的普通 BrowserSession 接入。

`listPage` 支持已从站点导航观察到的 12 个榜单 slug，以及已观察到的 14 个文库入口；未知 mode/rank/category 明确失败。文库分类数字 ID 是适配器给观察到的入口分配的稳定本地序号，实际请求路径使用观察到的 slug。列表页解析已观察到的 `.rank_d_list` / `.rank_d_b_name > a`；分类入口本身曾受挑战页限制，分类页的 HTML 卡片结构仍未实测，结构不匹配时会抛格式错误。

默认客户端每项操作新建并关闭；注入 `http.Client` 时归调用方所有。普通请求最长 15 秒，详情整体最长 20 秒，每响应最多读取 2 MiB，单个 URL 最多跟随 2 次同源 HTTPS 重定向，列表书数、卷数、章节数和页码均有限制。没有重试、账号状态或 Cookie 读取；响应 4xx/5xx、超时、超大响应、非本站重定向和归属不匹配都会失败。

## 实测页面证据

以下是本次适配专用的 **4/4 次匿名 GET**，每次超时上限 15 秒、每响应上限 2 MiB。没有继续发出第五次 GET。

| 次数 | URL | 状态 / 耗时 / 大小 / charset | 页面证据 |
| ---: | --- | --- | --- |
| 1 | `https://www.linovelib.com/novel/2844/catalog` | 200 / 1,637.5 ms / 50,818 B / `text/html; charset=UTF-8` | SeaBed 整本目录共 224 个章节链接，首章 `278138`，最后章节号到 `278370`。标题为 SeaBed，目录根为 `#volume-list`，共有 16 个 `.volume`。卷名 `h2.v-line`；章节 DOM 为 `#volume-list > div.volume.clearfix > ul.chapter-list.clearfix > li.col-4 > a[href]`。实际锚点 `/novel/2844/278138.html`，因此新适配器的 `bili:2844:278138` 与站点章节 URL 数字一致。 |
| 2 | `https://www.linovelib.com/novel/2139/catalog` | 200 / 800.1 ms / 88,142 B / `text/html; charset=UTF-8` | Re 目录共 413 个章节链接、47 个卷。`cid=76673` 的标题为“序章『开始的余温』”，实际链接为 `/novel/2139/76673.html`；旧形式 `bili:2139:76673` 与网站书章 ID 一致。首个链接 `129550` 是插图项。 |
| 3 | `https://www.linovelib.com/wenku/` | 403 / 462.3 ms / 5,479 B / `text/html; charset=UTF-8` | 标题 `Just a moment...`，Cloudflare 页面带可见挑战标记。没有继续跟随、运行脚本或尝试绕过。文库总入口未通过匿名 GET 验证。 |
| 4 | `https://www.linovelib.com/top/monthvisit/2.html` | 200 / 902.9 ms / 96,616 B / `text/html; charset=UTF-8` | 返回月点击榜第 2 页和 30 本书；可据 URL 验证真实分页路径。卡片为 `.rank_d_list`，书名为 `.rank_d_b_name > a`。响应摘要只捕获到当前榜单页签，页码锚点未观察到；实现先读取 `.pagebar .pages a[href]`，缺省时将 30 条满页作为可继续到下一页的下界，不声称已知站点总页数。 |

这些逐页响应摘要在 [continuation-site-get-summary.json](../../../build/bili-site-2026-10/probe/continuation-site-get-summary.json)；用于核对选择器的无正文最小目录片段在 [seabed_catalog-minimal.html](../../../build/bili-site-2026-10/probe/seabed_catalog-minimal.html) 与 [re_catalog-minimal.html](../../../build/bili-site-2026-10/probe/re_catalog-minimal.html)。两份片段保留公开目录链接，不含章节正文。

其余选择器来自先前匿名实测页面：主页卡片 `div.index_tpic_info`；月榜卡片 `div.rank_d_list`、书名 `div.rank_d_b_name > a`、分类/作者区 `.rank_d_b_cate`、简介 `.rank_d_book_intro`、快捷目录 `.rank_d_book_manage a`；详情元数据 `h1.book-name`、`div.book-html-box`、`.book-info`、`.book-dec`、`.book-img img`、`.book-side .book-author a[href*="/authorarticle/"]`，卷入口 `.book-vol-chapter`。详情样本 `/novel/4649.html` 公开提供 `/novel/4649/catalog`，说明详情页不含完整章链接、整本目录应单独读取。

站点导航里观察到榜单 `monthvisit`、`weekvisit`、`monthvote`、`weekvote`、`monthflower`、`weekflower`、`monthegg`、`weekegg`、`lastupdate`、`postdate`、`goodnum`、`newhot`；文库 slug 包括 `dengekibunko`、`fujimibunko`、`kadokawabunko`、`emuefubunkojei`、`famitsubunko`、`gagraphicbunko`、`hobbyjapanbunko`、`ichijinsha`、`shueisha`、`shogakukan`、`kodansha`、`teenagebunko`、`other`、`chineselightnovel`。这些来自此前已保存的主页/榜单导航扫描；此轮没有请求任一分类详情页。

主代理报告：在正常主页加载等待约 4 秒后，普通 Edge/WebView 原生表单搜索 `seabed` 跳转到 `https://www.linovelib.com/novel/2844.html`（SeaBed）。这是 BrowserSession 的实测结果，不是本次 4 次匿名 GET 的一部分。当前代码将搜索交给主代理注入的 BrowserSession 回调，不复制表单保护逻辑，也不获取或导出 Cookie。旧的直接匿名 POST 空响应记录仍见 [WEBSITE-probe.md](WEBSITE-probe.md)；不能把该旧 POST 当作搜索失败或成功的证据，因为浏览器正常初始化后的实际站端搜索已由主代理确认。

## 测试与执行记录

- `D:/CodexToolchains/flutter-3.29.3/flutter/bin/dart.bat format lib/sources/bili_site_source.dart test/bili_site_source_test.dart`：完成。
- `D:/CodexToolchains/flutter-3.29.3/flutter/bin/flutter.bat analyze --no-pub lib/sources/bili_site_source.dart test/bili_site_source_test.dart`：`No issues found!`。
- `D:/CodexToolchains/flutter-3.29.3/flutter/bin/flutter.bat test test/bili_site_source_test.dart`：14 项通过。覆盖两 GET 详情目录、卷/章顺序和归属、旧 cid 76673、错书 cid 拒绝、搜索只委派、榜单真实页码路径、主页卡片、错误状态/超大响应/超时/超额重定向/跨域重定向及稳定 ID。
- 所有 HTTP 测试均使用离线 `MockClient`；未额外发送站点请求。

## 桥复核

已读并核对：

- `lib/sources/book_source.dart`：`BookSource`、`SourceBookDetail`、`SourceChapter`、`SourceId.bili` 和既有来源 ID 解析。
- `lib/sources/bili_api_source.dart`：确认历史适配器的 ID 形式、榜单页本地标题过滤，以及详情后逐卷并发请求的行为；本次没有修改该文件，也没有请求旧 API。
- `lib/sources/source_api.dart`：核对 Bili 搜索路由与目录搜索标记，以便新适配器保留来源 ID、由回调承接站端查询。
- `docs/qa/optimization-2026-10/BILI-upstream-parser-review.md`、`docs/qa/bili-site-2026-10/WEBSITE-probe.md` 和 `build/bili-site-2026-10/probe/continuation-site-get-summary.json`：复核此前页面证据及本次允许的 4 次请求记录。

## 未测与限制

- 这轮没有再次读取 SeaBed 详情页、章节正文或站点 JS；主代理负责 BrowserSession 正文加载。详情的元数据选择器取自此前真实 `/novel/4649.html` 页面证据。
- `/wenku/` 得到 HTTP 403 挑战页；没有验证分类页卡片 DOM。分类入口 URL 有导航证据，但分类模式当前只接受已知 `.rank_d_list` 结构，实际页若结构不同会显式报格式变化。
- 月点击榜第 2 页的 200 响应证实页码路径和 30 条分页内容；没有测到页面最大页数/下一页锚点，因此最大页数可能只是下界。
- Searcher 回调由主代理 BrowserSession 实现；适配器只验证委托分页与返回书籍 ID 形状。账号权限、搜索限制、章节正文解码不属于本次实现或验证范围。
- 没有挑战绕过、认证、Cookie 读取、重试，也没有访问或导出账号数据。
