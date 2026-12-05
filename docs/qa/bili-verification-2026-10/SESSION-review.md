# Bili 验证会话与缓存复核

**结论：** 大部分会话隔离与预算约束在代码路径上成立，但有两处具体缺口需要修正：章节探针可能在正文节点与挑战页标记共存时误报成功；文档快照缓存把所有获准主机视为同一主机。其余检查未发现能够越过源版本、同站 URL 校验或公开导航 allowlist 的路径。

## 具体发现

1. **章节探针的挑战检测晚于正文节点查找。** [bili_site_dom.dart](D:/Projects/LiteTale/lib/utils/bili_site_dom.dart:125) 先取 `#TextContent,#acontent`，只有 `root` 不存在时才检查挑战标题和 `#challenge-*` 标记（约 128–138 行）。如果验证页保留了正文节点、或原站把挑战标记叠加在已有正文 DOM 上，脚本会抽取正文并置 `ready=true`，没有 `verificationRequired`；[adoptVisiblePage](D:/Projects/LiteTale/lib/services/bili_browser.dart:128) 因而无法拒绝该页面。文档探针先查挑战、章节探针应采用相同顺序。未联网，本次不能证明原站当前会返回这种组合 DOM；这是由控制流确认的缺口，不是对实际站点现状的断言。

2. **文档快照缓存跨越了所有 Bili 站点主机。** [_probeKey](D:/Projects/LiteTale/lib/services/bili_browser.dart:107) 对任意 `document` 将 host 替换成固定的 `bili-public-document`，而 [document](D:/Projects/LiteTale/lib/services/bili_browser.dart:419) 在加载/导航前直接查缓存。因而同一个 path/query 的快照可在 `www.bilinovel.net`、`bilinovel.net`、`www.linovelib.com` 和 `linovelib.com` 间互用；写入时 URL 也会改写成 request target。`_verifiedProbe` 仍先要求目标通过 allowlist，所以这不是访问未许可 URL 的绕过，但它会把一个主机验证的 HTML 当成另一主机页面，超过已说明的移动/桌面目录回退用途。建议仅对已确认需要回用的 `/novel/<nid>/catalog` 主机组合建别名，其他文档缓存键保留真实 host，并覆盖“不同主机同路径不能命中”的单测。

## 已确认的约束

- **来源与生命周期：** `adoptVisiblePage` 在读取和平台持久化后都检查 `activeSource == bili`、`sourceRevision == request.revision`、当前页仍挂载且验证操作仍在进行（[bili_browser.dart](D:/Projects/LiteTale/lib/services/bili_browser.dart:128)、约 178–180 行）。验证页取消会将 `_closed` 置位；恢复按钮只在成功、源/版本未变且原错误对象仍相同时调用重试。持久化失败或超时会在缓存写入和成功返回前抛错，不触发重放。
- **书/章/query：** 章节目标通过书号与章号路径正则核验，实际 URL 的 path 必须相同；验证快照还逐项比较 `queryParametersAll`，允许参数次序变化但不允许值或重复参数列表变化（约 140–150 行）。下一页链接要求同书同章分页。搜索第 2 页的响应也匹配目标 path 和完整 query（约 513–526 行）。未发现书号、章号或 query 被省略的接纳路径。
- **导航与缓存容量：** 缓存读取前会调用 `allowsNavigation`（约 115–122 行）；该 allowlist 限定 HTTPS、无 userinfo、批准的主机与路径。快照按 revision/2 分钟 TTL 清理，最多 8 项且总计不超过 2 MiB。以上限制不消除第 2 项的获准主机间复用问题。
- **操作预算：** `_operation` 的总时钟覆盖排队、renderer attach、操作及清理；attach 使用剩余总预算，每个实际平台命令最多 5 秒。文档操作另限 15 秒，其余默认 30 秒。自动验证等待从首次 pending 开始且最多 6 秒，仍受同一总预算约束（[bili_browser.dart](D:/Projects/LiteTale/lib/services/bili_browser.dart:359)、约 390–402 行）。
- **验证页与 Cookie：** 验证页初始化 15 秒，桌面模式/打开页面/确认脚本/持久化各有 5 秒上限，dispose 最多等待 2 秒。`WenkuWebView` 的 `enableVerificationCookies` 默认 `false`；只有 Bili renderer 与 Bili 验证页显式开启 Android 第三方 Cookie 接收。[Wenku8BrowserHost](D:/Projects/LiteTale/lib/widgets/wenku8_browser_host.dart:74) 不传该选项，保持默认策略。持久化调用平台 `CookieManager.flush()`，Dart 不读取或导出 Cookie 值。

## 复核边界与桥复核

已只读检查 `lib/services/bili_browser.dart`、`lib/utils/bili_site_dom.dart`、`lib/widgets/bili_verification_page.dart`、`lib/widgets/wenku_webview.dart`、`lib/widgets/bili_browser_host.dart`、`lib/widgets/wenku8_browser_host.dart`、`lib/widgets/bili_recovery_button.dart`、`android/app/src/main/kotlin/opensource/wild/MainActivity.kt` 和相关 Bili 测试源码。桥复核：报告中的判断均来自本地源码控制流；没有调用网站、读取 Cookie/令牌/账号数据、安装或操作模拟器，也没有运行测试。没有检查 Flutter 插件的设备运行时行为，也未验证实际挑战 DOM 是否同时含 `#acontent`。平台持久化超时使用 Dart `Future.timeout`，其底层平台调用不会被取消；但超时之后控制流不写缓存、不返回验证成功，也不触发来源重试。

本任务不改代码、不跑测试。请主代理将两项缺口纳入实现修复与回归验证；其他通过项仍需由其 Android QA 实证。
