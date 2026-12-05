# 文库8会话持久化改动审查（0.1.14）

## 结论

审查范围内未发现会阻断当前 Android 登录会话保存与重启后读取的代码问题。登录成功路径先检查同源页面状态，再等待 Android `CookieManager.flush()` 返回，随后保存当前配置 host 的登录标记；flush 抛错时不会写新标记。主代理另同步：授权账号在真实 Android 设备完成一次登录并重启后，首页推荐、封面、详情、目录和双页正文均已显示。该设备验收由主代理执行，本报告不把 fake 测试或本地标记当成在线会话验证。

仍有三项非当前 Android happy path 的边界，以及一项登录状态一致性风险需要留意。它们不会推翻上述设备结果，但建议后续补上明确保护和测试。

## 有证据的风险与边界

1. **登录成功分支没有要求页面 ready（低到中风险）。** `lib/services/wenku8_browser.dart:390-406` 在收到页面完成事件后检查了同源和 challenge，但只要 `authenticated == true` 就 flush 并写 `_loginKey`；同一状态脚本同时返回 `ready`（`477-494`），而 `adoptVisiblePage` 明确要求 `ready == true`（`427-428`）。页面完成回调通常意味着主页面已就绪，但代码本身没有把这一条件设为标记前提。建议登录分支也要求 `state['ready'] == true` 后才接受认证；用 fake port 返回 `authenticated: true, ready: false` 验证不调用 `persistSession`、不写登录标记，并继续等待或报出可理解错误。

2. **过期会话被发现后，认证 UI 状态不会同步失效（中风险边界）。** `lib/sources/source_api.dart:61-64` 在 browser 模式下仅通过本地 host 标记回答 `preLoginState()`；真正访问首页时，`lib/services/wenku8_browser.dart:271-275` 遇到 `/login.php` 重定向会清标记并抛错。这个清标记路径没有通知 `AuthCubit`，而 `lib/pages/home/index_page.dart:121` 仍按 Cubit 的 `authenticated` 状态显示登录后界面。因此，Cookie 在外部失效时，启动可先显示已登录，首次首页读取虽能发现失效并清 marker，界面状态仍可能保持已登录。建议让“检测到 login redirect”也使认证状态转为未登录，并覆盖“marker 存在、首页重定向、marker 清除、UI 状态转 unauthenticated”的测试。失败的再次登录也不会清掉此前已有的 marker（`wenku8_browser.dart:370-415`）；这是保留旧会话的行为，不是本次失败请求新写入标记，但说明该标记不能单独证明当前 Cookie 有效。

3. **Windows WebView 没有应用调用方传入的主框导航限制（平台边界）。** `lib/widgets/wenku8_verification_page.dart:49-55` 和 `lib/widgets/wenku8_browser_host.dart:69-73` 都传入了 host 导航过滤器；`lib/widgets/wenku_webview.dart:56-75` 的 Android/iOS `NavigationDelegate` 会对主框应用它，但 Windows 分支（`21-55`）没有注册等效拦截。其余处理仍在提取、登录脚本和 adopt 阶段检查同源，因此本次没有证据表明它能绕过 Android 的 host 校验或导致外站登录被接受；不过 Windows 页面仍可主框跳到外站，和该过滤器的调用契约不一致。建议给 WebView2 加导航拦截，或明确限制使用场景，并用重定向到外域的测试验证导航被阻止。

4. **验证码表单缺少可选持久化选项时仍会把登录记为已保存（条件边界）。** `lib/services/wenku8_browser.dart:573-587` 会从 `usecookie` SELECT 选择最长的可用正数值；若没有符合条件的 option（或字段不存在），脚本仍提交表单而不报错。后续只看 DOM 登录状态、flush、写 marker。这样的页面可能成功登录却只获得临时 Cookie，重启后 marker 仍先让 `preLoginState()` 返回 true。现有真实 Android 重启验收说明当前站点所用页面配置可以工作；未检查站点实时 DOM，不能断言当前页面会触发该边界。建议对“可持久化选项缺失或全禁用”的 fixture 增加测试，并在无法确认持久值时不宣称可跨重启保存（例如不给 durable-login marker，或向用户呈现临时会话状态）。

## 已确认的正向约束

- `sameOrigin` 要求 HTTPS、配置 host 完全匹配、443 端口且 URL 不带 userinfo（`wenku8_browser.dart:220-235`）；`enable` 还重新核对当前配置 host（`84-90`）。没有发现放宽域名校验或向第三方代理发送凭据的代码。
- 自动登录脚本要求当前地址和表单 action 都是配置站点 `/login.php`、POST 方法，并将验证码提交到生成图片时记录的 transport（`192-209`、`550-590`）。没有自动重发登录 POST。
- Android `persistSession` 通过方法通道调用 `CookieManager.flush()`；浏览器成功登录在该 await 完成后才写 `_loginKey`（`wenku8_browser.dart:398-405`、`wenku_webview.dart:108-115`、`MainActivity.kt:46-63`）。显式验证页的 `adoptVisiblePage` 也先校验同源、ready 和 challenge，再 flush、启用当前 host、最后写认证标记（`wenku8_browser.dart:418-442`；调用位于 `wenku8_verification_page.dart:146-155`）。没有发现输出或复制 Cookie 值的路径。
- 首页不是根据标记伪造书目：`Wenku8Source.discover()` 实际调用 browser `home()` 并执行页面提取和解析（`source_api.dart:146-151`、`wenku8_browser.dart:285-302`）。本报告未访问真实网络、账号或 Cookie，也未构建、清理或重置工程。

## 建议验收用例

- 登录 POST 后分别模拟 `ready=false`、challenge、loginError、外域 URL 和 authenticated DOM；只有同源、ready、无 challenge 且认证 DOM 成立时才执行 flush 并写当前 host 标记。
- 模拟 `persistSession` 成功和抛错，检查成功顺序为 flush → host marker，失败不产生新 marker。
- 预置 marker 后模拟首页重定向到 `/login.php`，检查 marker 被清除且 AuthCubit/UI 转为未登录；模拟刷新后仍保留有效会话时不得因一次错误密码而错误清除仍有效会话。
- 为 `usecookie` SELECT 覆盖多选项、disabled 项、没有正数选项和没有字段的 fixture，确认无法确认持久选项时不会对重启持久性作成功标记。
- 对 Android 和 Windows 分别测试主框外域跳转被阻止；保留同源登录、首页和资源子框所需行为。

以上是静态代码审查结果，不替代主代理的视觉验收或真实设备验证。
