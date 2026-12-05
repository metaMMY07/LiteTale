# Bili 冷启动时序复核

## 结论

把首次 renderer 的初始化/attach 等待限制为 5 秒确实不合理：这段等待覆盖 host 创建、`WenkuWebView.initialize`、初始化后的 Flutter rebuild、`endOfFrame` 和 `session.attach`，不是一次已挂接平台命令。复核起始时看到的旧实现将 `await _renderer()` 放在 `command` 内；若冷启动到 attach 超过 5 秒且操作总预算仍有余量，便会错误返回“哔哩网页组件响应超时”，同时触发失效代数并替换 renderer。

复核期间主代理已在当前工作树拆开该边界：现代码对 `_renderer()` 使用 `totalLimit - clock.elapsed` 作为启动等待上限，超时使当前 generation 失效；attach 后 `setDesktopSite`、`loadUrl`、`executeScript` 仍经过最多 5 秒的 `command`。这是符合总预算、代数隔离和平台命令限制的最小修复。源码复核不能证明该改动已通过实际冷启动，也不能断定先前 `q.restart` 的失败实际发生在 attach。

## 可复核时序

1. Bili 操作启动总计时并入队。首页 `document` 的预算是 15 秒，普通操作默认 30 秒；剩余时间也计入排队时间。
2. 首次 `_renderer()` 没有 `_port`，建立 attachment completer、置 `requested` 并通知 host。host 因而创建 Offstage renderer。
3. `BiliBrowserHost._initialize` 等 `web.initialize(...)` 返回，检查 generation，`setState(initialized: true)`，等待 `WidgetsBinding.instance.endOfFrame`，再调用 `session.attach`。原实现的 5 秒包装器覆盖整个步骤 2 到步骤 3 的等待；超过 5 秒即触发该问题。失效后 `_invalidate()` 递增 generation，host 的 `ValueKey(rendererGeneration)` 更换 renderer，旧初始化后续的 generation 检查会拒绝迟到 attach。
4. 当前实现把 renderer 等待限制在该次操作剩余预算内。超时仍使当前 generation 失效；成功 attach 后，每个 port 命令仍由原 5 秒命令限制保护。它也避免了直接采用 Wenku8 固定 18 秒而延长 Bili 操作总预算。
5. 即使出现相同的“组件响应超时”提示，也可能是 attach 之后的 `setDesktopSite(false)`、导航或脚本执行超过 5 秒。单靠提示文本不能反推出冷启动失败的具体步骤。

## 与 Wenku8 的对照

Wenku8 的 `_commands()` 先等待 `_renderer()`；renderer attachment 单独受 `pageTimeout`（默认 18 秒）限制，成功后才由 `_BoundedBrowserPort` 将真实 port 命令限制到最多 5 秒。两边 host 都是在 `initialize`、`setState`、`endOfFrame` 后 attach，所以 renderer 等待确实覆盖完整组件启动和首帧阶段。Bili 当前代码选择操作剩余时间作为 attachment 上限，保留自己的 15/30 秒总预算，比固定 18 秒更贴合其队列/页面操作预算。

## 桥复核

已复核冷启动现象对应的时序边界和主代理当前的修复形态。报告区分了修复前的可验证失效路径和当前工作树中的修复；没有查看运行日志、账号或 Cookie，也没有推断 `q.restart` 实际失败于 `initialize`、首帧、attach 或后续 port 命令。实际失败步骤和修复后的冷启动表现需由主代理通过安装验收确认。

## 查阅与限制

已读：`lib/services/bili_browser.dart`（总预算、renderer 等待、命令包装和失效代数）、`lib/services/wenku8_browser.dart`（renderer 与 port 命令边界）、`lib/widgets/bili_browser_host.dart`、`lib/widgets/wenku8_browser_host.dart`（初始化与 attach 顺序）、`lib/widgets/wenku_webview.dart`（平台初始化）。

未联网、未跑测试或模拟器、未读日志/账号/Cookie，未修改生产或测试代码；未测实际冷启动时长和修复后的设备表现。本结论是源码时序复核。
