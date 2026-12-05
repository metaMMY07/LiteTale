# 文库8书源切换与登录标记诊断（0.1.14+49）

## 结论

静态代码没有显示“选轻小说百科”会直接清除文库8登录标记。`selectSource()` 只写 `litetale.active_source` 并更新 `activeSource`；它既不调用退出登录，也不改浏览器登录标记。`sourceRevision` 也不会由书源下拉框递增。

目前唯一能在普通文库8页面读取过程中清标记的路径，是 WebView 在读取首页或其他页面时，确认同源页面已就绪且跳到了 `/login.php`。该分支会先把当前 host 设为浏览器模式、清空登录标记，再通知 `AuthCubit` 重查状态。真实 Cookie 若刚好失效，这属于检测到会话失效；但现有证据不能确定本次交付步骤是否走到了这条分支，也不能据此认定书源选择导致了登出。

测试脚本有一个独立且明确的脆弱点：`source()` 打开下拉框后立即查找菜单项；底层 `q.tap()` 最多检查三次、间隔约 0.4 秒，找不到即抛错。该失败会在“公开书源”断言、重启及切回文库8之前终止，所以本次中断没有证明书源切换已完成。下方把它与认证状态变化分开讨论。

## 登录标记的所有写入路径

`Wenku8BrowserSession` 将 `litetale.wenku8.browser_login_host` 保存为 host 字符串。运行时代码中只有以下写入点（全库搜索该 key 后，除读取、测试和文档外没有其他生产写入者）：

| 位置 | 写入 | 触发条件 |
| --- | --- | --- |
| `lib/services/wenku8_browser.dart:290` | 空字符串 | `_navigate()` 对非登录目标发现已就绪的同源 `/login.php` 页面，且请求 host 仍是当前配置 host；随后发出 `sessionInvalidations` 事件。 |
| `lib/services/wenku8_browser.dart:464` | 当前 host | 登录 POST 后同源页面报告 `ready` 且已认证，并且 `persistSession()` 完成。 |
| `lib/services/wenku8_browser.dart:501` | 当前 host 或空字符串 | `adoptVisiblePage()` 接受同源、就绪的登录页/首页后；快照 `authenticated == false` 时会清空。 |
| `lib/services/wenku8_browser.dart:508` | 空字符串 | `signOut()` 一开始即清空，然后才视浏览器模式决定是否访问站点退出页。 |

`hasSavedLogin()` 不是刷新或清理操作，只比较存储值是否等于当前规范化 host（`wenku8_browser.dart:79-88`）。成功登录到另一个 host 会把旧 host 字符串覆盖为新 host；改 host 本身则不会清旧值，但会使它与当前 host 不匹配，从而让 `hasSavedLogin()` 返回 `false`。`ApiHostCubit.updateApiHost()` 和 Rust `set_api_host()` 仅更新 API host，不直接清浏览器登录标记（`lib/cubits/api_host_cubit.dart:28-45`、`rust/src/lib.rs:138-142`）。

`adoptVisiblePage()` 的清空分支是另一个非退出按钮路径：接受页面快照后按 `authenticated` 写入 host 或空值（`wenku8_browser.dart:478-502`）。它由站点验证页的“验证完成并返回”路径调用（`lib/widgets/wenku8_verification_page.dart:139-156`、`159-174`）。代码只证明此路径存在；没有证据表明本次交付步骤打开或提交了该页面。

## `AuthCubit` 何时会变成未登录

- 启动初始化调用 `preLoginState()`；若其返回 `false` 或抛错，`init()` 会发出 `unauthenticated`（`lib/pages/auth_cubit.dart:173-209`）。浏览模式下 `preLoginState()` 只依据当前 host 的本地标记判断（`lib/sources/source_api.dart:61-64`）；它本身不验证在线 Cookie。
- 收到浏览器会话失效事件后，Cubit 再跑 `preLoginState()`；结果为 `false` 或抛错才发出 `unauthenticated`（`auth_cubit.dart:86-118`）。登录进行中会跳过该事件。
- 显式 `AuthCubit.logout()` 会同步发出 `unauthenticated`（`auth_cubit.dart:166-171`）。设置页的“退出当前书源”先调用 `api.logout()`，成功后才调用它（`lib/widgets/source_settings.dart:98-115`）。
- 登录请求失败进入 `AuthStatus.error`，不是直接变成 `unauthenticated`（`auth_cubit.dart:121-164`）。

来源切换、`sourceRevision` 改变和 API host 更新都没有被 `AuthCubit` 订阅。因而它们自身不会改认证状态。来源设置页显示的“已保存登录/未登录”取自 `AuthCubit.state`（`lib/widgets/source_settings.dart:58-74`），不是点击时重新查询标记或远端 Cookie；标记与 UI 状态可能存在异步短暂差异。

## 来源与页面刷新触发链

```text
下拉选择
  -> selectSource 写 active_source，并通知 activeSource
  -> HomePage._sourceChanged 重建、刷新书架和历史、尝试自动签到
  -> IndexPage 的 key 含 activeSource/sourceRevision，来源变化时发现页会重建
  -> 文库8来源的 RecommendPage 发起 index/home 读取
  -> 若同源页面已就绪并落到 /login.php：清当前 host 标记并发失效事件
  -> AuthCubit 重查本地标记为 false -> 未登录
```

这条链的前三步不清登录标记。最后三步发生与否取决于实际 WebView 导航。`IndexPage` 首页推荐会在创建时加载（`lib/pages/home/recommend_page.dart:21-25`）；浏览模式下 Wenku8 `discover()` 使用 `Wenku8BrowserSession.home()`（`lib/sources/source_api.dart:146-152`）。如果用户切换到其他来源时，先前启动的 Wenku8 `home()` 仍在等待导航，`RecommendCubit` 的代次/关闭检查只阻止旧结果更新推荐 UI；它不会取消已经运行的浏览器请求。浏览会话收到稍后的登录重定向时仍会执行清标记副作用（`lib/pages/home/recommend_cubit.dart:54-68`、`lib/services/wenku8_browser.dart:249-296`）。这构成“切换附近出现登出”的合理竞态候选，但不证明请求在本次确实发生，也不证明 Cookie 当时仍有效。

`sourceRevision` 的生产递增点为：从登录页返回后（`lib/widgets/source_settings.dart:91-93`）、显式退出成功后（同文件 `114`）、数据导入/恢复任务完成后（`lib/settings/data_settings_page.dart:283-285`）。`HomePage` 监听来源和 revision 并执行上述刷新（`lib/pages/home_page.dart:34-37`、`85-91`）；它们不会直接清 marker。切到“轻小说百科”时自动签到因来源不是文库8而立即返回（`home_page.dart:40-44`），推荐页也按当前来源加载。切回文库8后则可能新建 Wenku8 推荐页并发起一次实际读取。

改 host 会改变 marker 的匹配结果，但不直接发认证事件。`AuthCubit` 不监听 `ApiHostCubit`；当前进程若仍保留此前 `authenticated` 状态，设置页可暂时继续显示“已保存登录”，直到初始化或浏览器失效事件触发重查。此路径未见于交付步骤记录。

## 对本次自动化中断的证据边界

- `delivery_settings_and_source()` 在选择前要求并截图“已保存登录”，随后调用 `source('轻小说百科')`；脚本只有在成功切换及重启后才继续断言“公开书源”、切回文库8，并写入最终 `sourceSwitch` 结果（`tools/qa_wenku8_navigation_android.py:140-178`）。
- `source()` 顺序是点击“当前书源”，立刻 `q.tap(label)`，再固定等待两秒（`tools/qa_wenku8_navigation_android.py:31-35`）。`q.tap()` 只轮询 3 次（约 1.2 秒）后失败（`tools/qa_settings_android.py:53-61`）。所以脚本失败只说明这轮 UI 树中未及时找到匹配菜单项，或点击器路径出错；若错误确实是找不到菜单项，选择动作没有提交。
- 前置截图只能证明当时 UI 的 Cubit 状态是“已保存登录”，不能证明 WebView Cookie 在后续页面请求时仍有效；也没有失败点的 UI 树、导航结果、标记前后状态或事件时间线。
- 因此目前既不能把菜单项查找失败归咎于生产书源逻辑，也不能把随后观察到的“文库8未登录”归因于这次 tap。可能的后台导航、当前 Cookie 实际失效、host 状态差异，以及自动化节点短暂不可见仍未被区分。

## 最小下一步

1. **先稳定交付脚本的选择步骤。** 打开下拉框后轮询到目标项实际出现在当前 UI 树，再点击；随后验证控件展示的当前来源确实变成目标项，才继续重启/回切断言。不要以固定睡眠或菜单项查询失败推断 app 状态。
2. **如需判断生产行为，增加不含敏感内容的状态观测。** 记录单调请求编号、操作类别（home/list/detail 等，不记搜索词）、发起与完成时的 `activeSource`/`sourceRevision`、规范化 host、是否存在“当前 host 匹配的 marker”（仅布尔值）、导航结果是否为同源 `/login.php`、失效事件时间及 `AuthStatus` 前后值。不要记录 Cookie、凭据、DOM 正文或原始页面。
3. **用 fake WebView 覆盖延迟导航交错。** 先发起 Wenku8 首页读取，再改变 active source / revision，最后让 fake 页面返回 `/login.php`；验证标记清除、事件发出和 Cubit 状态变化的实际顺序。这个用例能证实竞态链，不需要设备或真实账号。只有观测证明确认登录重定向误判，才应考虑改生产失效策略；目前不建议绕过已确认重定向后的清理。

本报告为只读静态审查；未运行设备脚本、截图、测试或构建，也没有访问账号、Cookie、原始页面。`ask_dsh` 在本任务环境不可用；本报告不包含 DSH 桥复核或其验收结论。

## 根代理后续定位：测试脚本误点退出

上述报告写成后，根代理定位到实际的 QA 选择器错误。`q.matches(root, '当前书源')` 在没有完全相同节点时按子串匹配，因而同时命中包含该字段的合并卡片以及独立按钮“退出当前书源”。原 `tap_visible` 会跳过紧贴滚动视口上沿的合并卡片；第一轮改写后的“选最小节点”也必然选择面积较小的退出按钮。已登录时执行这两种 QA 点击都会触发真实退出；未登录时没有退出按钮，所以同一脚本看似正常。

现在只接受以换行分隔的标签中存在完整“当前书源”字段的节点，排除“退出当前书源”；点击该字段右侧的下拉箭头，再等待并验证目标选项。`build/wenku8-0.1.14/source-selector-regression.json` 记录有登录/退出按钮夹具下的选择器复核。这是 QA 修正，生产的来源选择逻辑未因本次排查更改。

先前网页登录页的非认证状态是真实的，但该状态出现在 QA 误触退出之后，不能作为来源切换丢失会话的证据。修正后的真实来源往返与重启验收记录，由根代理完成后写入 `docs/qa/0.1.14/device-checks.json`。
