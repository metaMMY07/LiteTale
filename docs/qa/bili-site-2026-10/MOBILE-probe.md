# 哔哩轻小说 Android Chrome 移动版页面探测

日期：2026-10-13  
工作目录：`D:/Projects/LiteTale`  
范围：只读检查 `www.bilinovel.net` 在提供的 Android Chrome 124 UA 下返回的移动 HTML；不访问 canonical `www.linovelib.com`，不操作模拟器，不读 Cookie 或账号数据。

## 结果

移动主页返回 HTTP 200 并留在 `www.bilinovel.net`。它是另一套 DOM：主页桌面选择器 `.index_tpic_info` 为 0；轮播使用 `ul#slideUl.slide-ul > li.slide-li > a.slide-a`，常规书卡大量使用 `li.module-slide-li > a.module-slide-a`，书名位于 `.module-slide-caption`、作者位于 `.module-slide-author`、封面在 `.module-slide-img img`。另有 `li.book-li > a.book-layout` 列表卡，标题为 `h4.book-title`，简介 `.book-desc`，元信息 `.book-meta`。本次 HTML 中检测到 226 个 `/novel/{nid}.html` 详情链接、220 个 `li.module-slide-li`、12 个 `li.book-li`；轮播前四个详情锚点的文字为空，标题由图片 `alt` 等内容承载。

主页返回文档没有 `<form>`，也没有可识别的搜索输入框。一次搜索入口复核发现 `a.search-guide[href="https://www.bilinovel.net/search.html"]`。它只证明主页有一个指向搜索页的入口；`/search.html` 的 HTML、表单 action/method/字段及实际查询结果 **未请求、未验证**。主页还引用公开静态脚本 `scripts/common.js?v0408b2`，本次没有读取脚本。

SeaBed 详情 `/novel/2844.html` 返回 HTTP 200，但详情解析器使用的桌面选择器全部未命中：`h1.book-name`、`.book-html-box`、`.book-info`、`.book-label`、`.book-dec`、`.book-img img`、`.book-side .book-author`、`.book-vol-chapter` 均为 0。HTML 类名摘要里出现 `.book-title`、`.book-title-x`、`.book-author-vv`、`.book-meta` 等新类，但本次脚本没有将标题、作者、卷或章元数据映射到它们；不要据此宣称移动详情已经解析成功。

SeaBed 原域目录 `/novel/2844/catalog` 返回 HTTP 403（5,849 B，UTF-8）。没有跟随、重试或尝试绕过；因此不能判断移动目录是否复用桌面 `#volume-list > .volume > .chapter-list` 结构，也没有取得移动端目录章节数或 cid。

## 请求日志与预算

这轮最多 4 次匿名 GET，每次 `timeout=15s`、读取上限 2 MiB；使用 `urllib` `ProxyHandler({})` 直连，禁止自动重定向。没有发送 Cookie header，也没有 Cookie handler。累计 4/4 GET：

| 次数 | URL | 状态 | 耗时 | 大小 / charset | 结果 |
| ---: | --- | ---: | ---: | --- | --- |
| 1 | `https://www.bilinovel.net/` | 200 | 1,245.1 ms | 175,765 B / UTF-8 | 页面标题正常；主页结构识别出 226 个书籍详情链接，0 个桌面 `.index_tpic_info`，0 个搜索表单/输入。 |
| 2 | `https://www.bilinovel.net/novel/2844.html` | 200 | 909.2 ms | 51,193 B / UTF-8 | 详情桌面选择器全为 0；仅记录到移动版类名统计，标题/作者/卷章映射未建立。 |
| 3 | `https://www.bilinovel.net/novel/2844/catalog` | 403 | 286.8 ms | 5,849 B / UTF-8 | 停止；没有解析或绕过该响应。目录结构未测。 |
| 4 | `https://www.bilinovel.net/` | 200 | 1,051.6 ms | 175,765 B / UTF-8 | 专门复核搜索入口；找到 `a.search-guide` 指向 `/search.html`，主页仍无 form。没有继续请求搜索页。 |

使用 UA 来自 [android-browser-compat.json](../../../build/bili-site-2026-10/android-browser-compat.json)：

```text
Mozilla/5.0 (Linux; Android 15; sdk_gphone64_x86_64 Build/AE3A.240806.043) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.6367.219 Safari/537.36
```

无正文最小结构及日志位于 [mobile-probe](../../../build/bili-site-2026-10/mobile-probe/)：`home-mobile-minimal.html`、`search-entry-minimal.html`、`mobile-probe-summary.json`、`search-entry-home.json`、[mobile-get-ledger.json](../../../build/bili-site-2026-10/mobile-probe/mobile-get-ledger.json)。SeaBed 详情元数据最小片段为空，因为被检查的桌面元数据节点在移动响应里全部缺失；未保存章节正文。

首次探测脚本已完成前三个 GET 并落盘摘要，最后向 Windows CP1252 终端打印中文时触发 `UnicodeEncodeError`；没有因该终端错误重发请求。第四次独立搜索入口探测正常结束。该打印异常不代表前 3 个 HTTP 请求失败。

## 桥复核

- 读取 `build/bili-site-2026-10/android-browser-compat.json`，使用其精确 Chrome 124 UA 与公开主页上下文。
- 读取 `docs/qa/bili-site-2026-10/SITE-adapter.md`，对照现有桌面 DOM 选择器及 adapter 的章节解析假设。
- 读取 `docs/qa/bili-site-2026-10/WEBSITE-probe.md`，核对先前 desktop/canonical 页面证据；本次没有重访 `www.linovelib.com`。
- 生产源码、共享测试和模拟器均未修改或操作。

## 失败与未测

- 主页未包含 HTML search form；只观察到 `a.search-guide` → `/search.html`。搜索页的 form action、method、字段，及 SeaBed 搜索结果未测。
- SeaBed 详情确实 HTTP 200，但本次只确认桌面解析选择器失效，没有验证移动详情真实字段对应关系。
- SeaBed `/catalog` 为 HTTP 403，移动章节树不可用；目录数量、顺序、章节锚点和旧 cid 一致性未测。
- 没有向 `www.linovelib.com` 重定向或发起请求，没有读取静态 JS，没有提交搜索，没有读章节正文，没有处理挑战页。
- 请求预算已用尽，没有进行第五次请求。所有已报告的 200、403 与 DOM 计数都对应实际响应；目录与搜索表单能力没有标为通过。
