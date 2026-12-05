# 正文渲染生命周期探测

日期：2026-10-14  
工作目录：`D:/Projects/LiteTale`  
范围：仅获取并静态阅读 `zation.js?v1004a4`；未执行脚本、未访问账号或 Cookie、未读取章节正文，也未尝试挑战处理或正文解码。

## 请求记录

唯一网络请求为一次匿名普通 GET：

| 项目 | 结果 |
|---|---|
| URL | `https://www.bilinovel.net/scripts/zation.js?v1004a4` |
| 状态 / 重定向 | HTTP 200；未重定向，最终 URL 与请求 URL 相同 |
| 耗时 | 468.5 ms |
| Content-Type / charset | `application/javascript` / 未声明 |
| 响应大小 | `Content-Length: 2140`，实际读取 2140 bytes；低于 2 MiB |
| 请求上限 | 15 秒；单响应 2 MiB；未重试 |
| 传输 | `urllib` `ProxyHandler({})` 直连、禁止自动重定向；未发送 Cookie 头 |
| User-Agent | 使用 `build/bili-site-2026-10/android-browser-compat.json` 中保存的 Android Chrome 124 UA |

保存的公开脚本参考为 [`zation.js`](../../../build/bili-site-2026-10/render-lifecycle/zation.js)，请求元数据为 [`zation-get-metadata.json`](../../../build/bili-site-2026-10/render-lifecycle/zation-get-metadata.json)。脚本 SHA-256：`AAB8FC0CA5C68E6EBC3A93E4118B455AD1346A53028EFCDD71D469BD4C547B9C`。没有保存任何正文响应。

## 源码能说明什么

这个脚本是可读的普通 JavaScript。`zation()` 和 `zation2()` 通过 `document.writeln` 插入 Google AdSense loader、`.adsbygoogle` 元素并调用 `adsbygoogle.push()`；脚本内有两个广告槽位。`zationx()` 在 `zh-cn` 分支为空。

对保存文件做静态文本检查，没有发现 `.csgo`、`#acontent`、章节或目录处理、DOMContentLoaded、MutationObserver、事件监听/派发或渲染完成标记。因此，这个脚本可确认是广告插入脚本，不能证明它负责章节渲染，也不能提供章节 DOM 的完成信号。脚本里没有 `.csgo`，所以它不能把 `.csgo` 定义为广告节点或原始正文标记。

## 与当前本地 probe 的桥复核

读取了 `lib/utils/bili_site_dom.dart`。当前 `biliChapterProbeScript` 在 `#acontent` 下发现 `.csgo` 时会提前返回未就绪（121–124 行）；正文遍历器也会过滤 class 名匹配 `csgo` 的节点（133–137 行）。因此，应用当前确实把 `.csgo` 当作“暂不读取正文”的哨兵。该假设写在本地代码注释中，但本次获取的公开脚本没有为这个语义提供依据。

根代理提供的真实浏览器观察是：连续首页→搜索→详情→目录→正文流程曾看到 122 个 `p`、重复组和 `.csgo`；新匿名上下文直接打开同章则看到 15 个 `p`、没有重复组或 `.csgo`。Re 章节也观察到两种不同 DOM 规模。本次没有重新访问章节页或读取正文。这些观察说明不同导航/初始化上下文对应不同的已观察 DOM 状态，但单个广告脚本不能确定差异由哪个站点脚本或流程造成，也不能证明 `.csgo` 的精确语义。

## 结论与限制

- 当前实现确实依赖 `.csgo` 作为等待信号；本次脚本证据不足以验证该信号。应将它视为尚未证实的站点行为假设，而不是已确认的渲染完成 API。
- `zation.js` 本身只说明 AdSense 广告插入。它不显示正文渲染生命周期，也没有可供本地 probe 使用的完成事件或标记。
- 已知浏览器观察支持“路径/初始化上下文会影响最终 DOM”，但无法据此断言需要可见验证、某个初始化脚本完成，或 `.csgo` 一定是广告/正文占位物。
- 本次未测其他站点脚本、内联脚本、章节页面源码、延迟加载时序、真实浏览器事件轨迹和正常渲染标记；没有再次打开章节页。Cloudflare/可见验证行为也未由本次请求验证。
- 没有绕过验证、伪造 token/Cookie、执行或反混淆脚本、解析章节正文、修改生产/测试代码、操作模拟器、删除文件或执行 Git 写操作。

## 阅读文件与 URL

- `build/bili-site-2026-10/android-browser-compat.json`：读取真实 Android Chrome 124 UA。
- `docs/qa/bili-site-2026-10/MOBILE-adapter.md`：复核先前移动适配任务的桥接上下文和已知边界。
- `lib/utils/bili_site_dom.dart`：核对当前 `.csgo` 等待/过滤逻辑；只读。
- `build/bili-site-2026-10/render-lifecycle/zation.js`：本次唯一 URL 响应的静态参考；未执行。
- `https://www.bilinovel.net/scripts/zation.js?v1004a4`：唯一网络请求，HTTP 200。

其余页面、脚本和事件均未测。
