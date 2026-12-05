# 正文渲染相关脚本静态探测

日期：2026-10-14  
工作目录：`D:/Projects/LiteTale`  
范围：对三个已在真实章节页观察到的公开 JavaScript URL 各发出一次匿名 GET，并静态检查保存的文本。未执行 JavaScript、未反混淆脚本、未访问章节页或读取正文，未读取会话/Cookie，也未尝试挑战处理、token 伪造或内容解码。

## 请求记录

请求使用 `build/bili-site-2026-10/android-browser-compat.json` 中的真实 Android Chrome 124 UA，通过 `urllib` `ProxyHandler({})` 直连。每次超时 15 秒、响应读取上限 2 MiB；不跟随重定向、不重试、不发送 Cookie 头。

| URL | HTTP / 重定向 | 耗时 | 类型 / charset | 读取字节 |
|---|---:|---:|---|---:|
| `https://www.bilinovel.net/themes/zhmb/js/chapterlog.js?v1006c1.7` | 200 / 0 | 390.0 ms | `application/javascript` / 未声明 | 37,571 |
| `https://www.bilinovel.net/themes/zhmb/js/readtools.js?v0809b1` | 200 / 0 | 469.0 ms | `application/javascript` / 未声明 | 70,292 |
| `https://www.bilinovel.net/scripts/common.js?v0922a3` | 200 / 0 | 375.0 ms | `application/javascript` / 未声明 | 38,868 |

三份响应均低于 2 MiB；最终 URL 与原 URL 相同，无重定向或请求错误。完整逐请求记录在 [`get-metadata.json`](../../../build/bili-site-2026-10/render-hooks/get-metadata.json)。保存的脚本参考及 SHA-256：

- [`01-chapterlog.js`](../../../build/bili-site-2026-10/render-hooks/01-chapterlog.js)：`c9afe4451109a6a66784b1d7cae1abaa0b96ff2e3c5ae7f2031672d528e05eb1`
- [`02-readtools.js`](../../../build/bili-site-2026-10/render-hooks/02-readtools.js)：`bdeb8ea0334da49a3cde9af417d8b906eefbea37a7e9cc664f87856bc880af6f`
- [`03-common.js`](../../../build/bili-site-2026-10/render-hooks/03-common.js)：`2c6a2786746e15889116e0d010c4cfb829f4b209abf602912a00e35ee2adfb04`

## 可读到的正文视图行为

`readtools.js` 的主体有可读命名函数和明确 DOM 选择器：`ReadTools.SetPagem`、`ReadPages.MakePages`、`ReadPages.ShowPage`、`ReadPages.RestorePages`、`BindFootLink`。`ReadTools.contentid` 指向 `acontent`，`pageid` 指向 `aread`；`SetFont` 直接改变 `#acontent` 的字号。

开启页模式时，`ReadPages.MakePages` 对 `#abox` 设置 `overflow:hidden`、固定宽高，对 `#apage` 设置高度、`columnWidth` 和 `columnGap`；`ReadPages.ShowPage` 用 `#apage` 的 `left` 值移动横向分页视窗。页面脚本还隐藏页模式下的 `#footlink`，并显示/更新 `#toptext`、`#bottomtext`。因此，这份可读代码确实会让屏幕只显示正文的一个视觉分页区域；它没有在 `ReadPages` 中删掉或重建 `#acontent` 子树，也没有可读的重复段落筛除逻辑。`#pinglun` 的显示切换和插图控件属于独立阅读设置。

可见的触发点包括：`DOMContentLoaded` 时调用 `BindFootLink`；`window.onload`、`load` 和 `resize` 会调用 `ReadPages.MakePages`；切换页模式也会调用它；`ShowPage` 在更新可见页后派发 `lazybeforeunveil`。这些是阅读工具与分页事件，源码没有将它们标为 `#acontent` 渲染完成事件。文件末尾对 `#acontent.innerHTML` 的 `&nbsp;&nbsp;` 替换是一行注释代码，不会执行。

页模式受 `usePageMode` 和保存的 `ReadTools.pagemid` 设置控制；`usePageMode` 检查浏览器 CSS columns 支持及站点公开的 `jieqiUserView.jieqiUserHonorId` 条件。该代码仅表明站点阅读工具有视觉分页分支，不能解释 `.csgo` 或重复段落的来源。

## 其他脚本与可见边界

- `chapterlog.js` 有一段可读的阅读历史前置代码，后面主体使用大量 `_0x...` 名称、字符串表和很长的混淆表达式。静态字面扫描未找到 `#acontent`、`#TextContent`、`.csgo`、`DOMContentLoaded`、`addEventListener` 或 `MutationObserver`；有一处 `innerHTML` 字面命中位于混淆代码中，无法据此确认它操作哪个节点或用途。为遵守边界，没有反混淆或推测其 DOM 行为。
- `common.js` 是通用 DOM/AJAX 工具库，包含通用 `setInnerHTML`、事件绑定等帮助函数；没有 `#acontent`、正文章节、`.csgo` 或正文生命周期的直接字面引用。通用 HTML setter 的存在不能证明页面正文调用了它。
- 三个文件的可读部分都没有给出 `.csgo` 语义或正文完成标记。脚本之外的内联代码、样式表、未请求脚本及浏览器执行时序没有检查。

## 对当前 DOM probe 的桥复核

读取了 `lib/utils/bili_site_dom.dart` 和 `lib/services/bili_browser.dart`，并复核前一轮报告 [`RENDER-lifecycle.md`](RENDER-lifecycle.md) 与桥接背景 [`MOBILE-adapter.md`](MOBILE-adapter.md)。当前 `biliChapterProbeScript` 以 `document.readyState !== 'loading'` 作为最早的页面读取门槛，选择 `#TextContent,#acontent` 后立即遍历节点；当前 checkout 中另有 `.csgo` 提前返回与 class 过滤逻辑。此次公开脚本检查没有为这两个 `.csgo` 规则提供支持。若主代理按计划移除未经证实的 `.csgo` 等待，三份脚本没有给出可替代它的明确正文完成事件。

`readtools.js` 说明实际页面可能使用 CSS columns 做视觉分页；因此，视觉可见区域和 `#acontent` 的完整 DOM 数量可能不同。但这不证明 DOM 内存在重复渲染段，也不证明应用应只提取当前分页中的文本。`chapterlog.js` 的混淆部分使其 DOM 副作用仍未测；浏览器中 raw/正常 DOM 的差异不能归因到这三份响应中的任何已确认事件。

## 结论与限制

- 已确认正常阅读工具可以用 CSS 多列、裁切容器和横向偏移显示局部正文页；可读代码没有隐藏或去重重复正文段落，也没有重写 `#acontent` 正文树的逻辑。
- 没有从这三份脚本发现可读的正文渲染完成事件、`.csgo` 标记或可替代等待信号。`lazybeforeunveil` 是换页后派发的事件，源码未把它定义成正文就绪信号。
- 对 `chapterlog.js` 混淆尾部只能报告不可判定；不据此猜测重写、隐藏或验证逻辑。其他脚本、内联代码、CSS、浏览器事件轨迹及页面视觉状态未测。
- 本轮恰好发出三个匿名 GET；无额外站点请求、无脚本执行、无 Cookie/token 操作、无正文读取、无模拟器操作，未修改生产或测试文件，也未执行删除或 Git 写操作。

## 桥复核读取清单

- `build/bili-site-2026-10/android-browser-compat.json`：复用已保存的 Chrome 124 UA。
- `lib/utils/bili_site_dom.dart`、`lib/services/bili_browser.dart`：本地 DOM 读取及浏览器调用桥，只读。
- `docs/qa/bili-site-2026-10/RENDER-lifecycle.md`、`MOBILE-adapter.md`：前序探测结论和桥接上下文。
- 本轮仅请求三条表中所列的公开 JavaScript URL；每条一次，均 HTTP 200。
