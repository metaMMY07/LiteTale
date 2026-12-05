# 哔哩轻小说移动站点适配

日期：2026-10-14  
工作目录：`D:/Projects/LiteTale`  
范围：更新 `BiliSiteSource` 以解析移动版 `www.bilinovel.net` HTML，同时保留先前验证的桌面版节点；不访问网络，不改 Browser service、Host 或 DOM probe。

## 实现结果

`BiliSiteSource` 现在以 `https://www.bilinovel.net` 为请求基址。首页解析 `li.module-slide-li > a.module-slide-a`、`.module-slide-caption` 和卡片内图片；榜单及文库页兼容桌面 `.rank_d_list`，并解析移动 `#list_content.jsBooks > li.book-li` / `ol.book-ol > li.book-li`。列表封面读取 `data-src`、`data-original` 后回退 `src`，标题优先读取移动 `.book-title` 或 `.module-slide-caption`，避免把作者文本接到作品名后；输出仍受 `maxBooks` 限制。书籍 ID 继续使用 `bili:<nid>`。

详情继续并行读取作品页与整本目录页，最多两次页面请求。作品名限定到 `h1.book-title`，取其最近 `.book-layout` 内的 `img.book-cover` 和 `.book-rand-a .authorname a`；移动版 `p.book-meta` 映射状态/标签，`a.book-status .book-meta-l` 映射更新时间，简介来自 `#bookSummary content`。桌面 `h1.book-name`、`.book-html-box`、`.book-info`、`.book-dec`、`.book-img` 和作者选择器保持支持。作品页和目录页标题必须匹配。

目录兼容桌面 `#volume-list > div.volume` 与移动 `#volumes > div.catalog-volume`。移动卷名取 `h3`，卷号从同卷 `/novel/{nid}/vol_{vid}.html` href 读取；章节按 `ul.volume-chapters a.chapter-li-a[href]` 的 DOM 顺序解析。桌面 `h2.v-line` / `.chapter-list` 仍可用。章节与分卷必须属于当前 nid，ID 继续使用 `bili:<nid>:<cid>` 与 `bili:<nid>:vol:<vid>`。

`mode=all` 第 1 页使用实测 `/wenku/`，后续页使用实测分页 href 格式 `/wenku/lastupdate_0_0_0_0_0_0_0_{page}_0.html`；分页总数从 `#pagelink a[href]` 解析并受 `BiliSiteBudget.maxPage` 限制（默认上限 100）。publisher 分类沿用旧桌面验证 slug，没有据本轮移动数据新增分类。搜索仍只委托注入的浏览器站端回调，不改为榜单过滤；作者搜索明确不支持。

HTTP 维持每请求 15 秒、详情整体 20 秒、每响应 2 MiB、最多两次同源重定向和请求页数/书卷章数限制；错误状态、超时、超限响应、跨域重定向、错书章节均显式失败。图片和链接只接受哔哩/linovelib 两个已知站点域名，页面重定向必须留在发起请求的同源。

## 离线验证

使用移动详情、目录、榜单/文库列表 fixture 和既有桌面 fixture 运行：

```text
D:/CodexToolchains/flutter-3.29.3/flutter/bin/flutter.bat test --no-pub test/bili_site_source_test.dart
```

结果：20 项通过。包含 SeaBed `278138`、卷 `278372` 的稳定 ID 与目录顺序、Re `76673` 旧章节 ID、2 GET 详情、移动与桌面解析、首页书数上限、文库第 2 页真实路径与 180 页响应值、搜索回调委托、错书章节、外站书卡/重定向拒绝、超时和响应字节限制。完整终端输出保存在 [`mobile-adapter-tests.log`](../../../build/bili-site-2026-10/mobile-adapter-tests.log)。

定向静态检查：

```text
D:/CodexToolchains/flutter-3.29.3/flutter/bin/flutter.bat analyze --no-pub lib/sources/bili_site_source.dart test/bili_site_source_test.dart
```

结果：`No issues found!`。

## 桥复核

- 复核 `lib/sources/book_source.dart` 的来源模型与稳定 ID 格式，`lib/sources/bili_api_source.dart` 的旧适配器 ID/卷章行为，以及 `lib/sources/source_api.dart` 的 Bili 搜索/浏览器回调接线；旧第三方 API 未调用。
- 复核 `docs/qa/optimization-2026-10/BILI-upstream-parser-review.md`、`docs/qa/bili-site-2026-10/WEBSITE-probe.md`、`SITE-adapter.md` 与刚生成的 `MOBILE-lists.md`，保留桌面 DOM 兼容及已测文库分页证据。
- 使用根代理提供的 `build/bili-site-2026-10/mobile-functional.json`、`mobile-edge-flow.json` 中移动详情和 SeaBed 目录证据作为 fixture 依据；没有读取或保存章节正文。
- 仅修改 `lib/sources/bili_site_source.dart` 与 `test/bili_site_source_test.dart`；测试输出写入 `build/bili-site-2026-10/mobile-adapter-tests.log`。没有操作模拟器或浏览器，也没有发出任何站点请求。

## 整合注意与未测

- 根代理正在修改 Browser service、Host 与 DOM probe。本适配依赖其文档 fragment 保留移动详情的 `.book-layout`、`h1.book-title` 与 `#bookSummary`，目录的 `#volumes > .catalog-volume`，以及列表 `#list_content` / `.book-ol` 容器和卡片；如果 probe 只返回叶节点，卷归属、封面或简介会缺失。
- 已将 `/wenku/lastupdate_0_0_0_0_0_0_0_{page}_0.html` 纳入 `mode=all`。Browser navigation allowlist 需要同步允许这一路径，否则浏览器 document loader 不能加载文库第 2 页。
- 移动版出版社分类 href/slug 未经本轮请求验证；保留旧 slug 作为兼容，不宣称移动分类通过。月榜移动页本轮没有页码锚点；现有榜型分页路径来自先前桌面实测。
- 这轮没有做真实浏览器最终联调、列表/详情视觉验收或应用级测试；由主代理整合 Browser DOM 输出后完成。
