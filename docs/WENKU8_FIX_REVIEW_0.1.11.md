# 文库8首页 403 修复复核

报告更新：2026-10-03（公网探测证据取自 2026-10-02）。工作目录 `D:/Projects/LiteTale`，版本仍为 `0.1.10+45`；本次未改版本、未提交、未发布、未运行 Android 构建或操作设备。

## 复现证据

用户截图 `D:/Tencent Files/3062278642/nt_qq/nt_data/Pic/2026-10/Ori/e08d2ff1fdfcf6a6324cdd1c6d5eb2b1.jpg` 显示文库8发现页把 `AnyhowException(Failed to get index: HTTP 403 Forbidden)` 和 Rust 回溯直接绘制在正文中。源码中首页接口由当前已校验的 Wenku8 主机请求 `/index.php?charset=gbk`。

2026-10-02 的公开只读探测使用 `UseCookies=False`，没有 Authorization 或 Cookie 请求头：

| 请求 URL | 状态 | Content-Type | 响应类别 |
| --- | --- | --- | --- |
| `https://www.wenku8.net/` | `403 Forbidden` | `text/html; charset=UTF-8` | HTML 含 `__cf_chl`、`just a moment`、`cloudflare` 标记 |
| `https://www.wenku8.net/index.php?charset=gbk` | `403 Forbidden` | `text/html; charset=UTF-8` | HTML 含相同 Cloudflare 挑战/拦截标记 |

完整探测记录：`build/wenku8-fix-public-probe.log`。这证明本次执行探测的网络也会在 Wenku8 根页和实际首页端点收到 Cloudflare 403；它不包含用户账号会话，也不能单独证明用户设备当时收到的响应类别或当前手机已经恢复。

## 修正

- `rust/src/wenku8/client.rs`：首页 GET 现在带当前 Wenku8 主机根页 Referer，并使用现有幂等 GET 的连接重试。首次收到 403 后，只在同一个配置主机下访问根页和 `login.php` 更新已存会话 Cookie，再重试首页一次。持续失败时，错误包含完整请求 URL、HTTP 状态和响应类别，不记录响应正文、Cookie 或账号信息。
- `lib/pages/home/recommend_page.dart` 与 `lib/utils/wenku8_network_error.dart`：错误页不再直接展示 Anyhow 异常和堆栈；显示简短说明、重试按钮。文库8 403/Cloudflare/连接错误还提供站点入口，其他书源只显示该书源的普通错误和重试，不会跳转到文库8验证页。
- `lib/widgets/wenku8_verification_page.dart` 与 `lib/widgets/wenku_webview.dart`：入口只使用 `ApiHostCubit` 已校验的 HTTPS `wenku8.net` 子域根地址；用户可在同站登录页处理账号验证，也可随时返回首页。页面从文库8专用 Rust API 预置现有文库8 Cookie，不读取或转发其他书源会话；网页新发的 Cookie 不回写 Rust CookieStore。
- `lib/utils/wenku8_home_dom.dart`：用户点“采用网页首页并返回”时，WebView 仅按 Rust `parse_index` 的选择器从当前首页提取分区标题、封面 URL、详情 URL 和编号，再生成只含这些字段的最小 DOM。提取脚本不读取登录表单、账号区域或整页 HTML。解析器要求同一配置主机的 HTTPS 根页、存在 `#centers` 且至少有一本文库8书目，并拒绝验证挑战、登录页、缺失结构、空列表和超限数据。
- `lib/pages/home/recommend_page.dart` 与 `recommend_cubit.dart`：验证页返回的 `HomeBlock` 仅在当前书源仍为文库8时进入推荐流，并使旧请求不能覆盖网页结果。网页结果带有只读备用提示和“重试原生首页”操作；若解析失败，验证页保留错误提示，原错误页的原生重试与重新打开验证入口仍可用。书目仍走既有文库8详情与封面路径。
- 未修改 Cookie 数据库格式、FRB 生成文件、账号密码处理、活动书源或各源本地数据。

## 验证

| 检查 | 结果 | 日志 |
| --- | --- | --- |
| Flutter Wenku8 host、网络错误文案和推荐页重试测试 | 10 passed | `build/wenku8-fix-flutter-regression.log` |
| Flutter 定向静态分析（本次 5 个 Dart 文件） | No issues found | `build/wenku8-fix-dart-analyze.log` |
| 最终 Dart 格式与静态分析复核（2026-10-03，5 个相关文件） | 格式化 0 个文件；No issues found | `build/wenku8-fix-final-analyze.log` |
| WebView DOM fixture、提取器 selector 契约、挑战/登录/外站/空 DOM 拒绝、推荐流 fallback 与源切换测试 | 13 passed | `build/wenku8-fix-webview-tests.log` |
| WebView fallback 相关 7 个 Dart 文件定向分析 | No issues found | `build/wenku8-fix-webview-analyze.log` |
| WebView fallback 定向格式化（7 个 Dart 文件） | 0 files changed | `build/wenku8-fix-webview-format.log` |
| Rust 首页请求夹具（403 后同域会话预热、保留已有账号 Cookie、单次重试、响应分类） | 2 passed | `build/wenku8-fix-rust-tests.log` |
| Rust API host 白名单测试 | 1 passed | `build/wenku8-fix-rust-host-tests.log` |
| `cargo fmt --check` 与 `git diff --check` | passed | 命令结果无输出 |

Rust 定向测试使用单独的 `D:/CodexToolchains/target/wenku8-fix-0.1.11-20261002-msvc`，没有占用仓库共享 Cargo target；编译输出含 unused/dead-code 告警，测试结果均通过。

## 剩余限制

匿名公网探测确认该探测网络收到 Cloudflare 挑战页；没有账号登录，也没有在用户设备上复测，因此不声称原生网络已恢复。WebView 与 reqwest 使用不同 Cookie 容器，新发的验证/登录 Cookie 不会写回 Rust 数据库；若用户在浏览器中看到完整推荐首页，应用可以直接用其中的书目作为当前会话内备用流，即使 Rust 首页接口仍返回 403。若 WebView 仍被拦截、没有首页推荐 DOM 或站点更改页面结构，页面会提示失败，不会把验证页或空 DOM 当作成功，并保留原生重试入口。Android 视觉验收和设备验收由主代理完成。

## 主代理整合说明（2026-10-03）

子任务报告开头的 0.1.10+45 是提交时的版本。正式整合为 0.1.11+46，APK、版本/签名/16 KB 校验和覆盖安装已完成，见 [发布记录](releases/0.1.11.md)。主代理增加了预置文库8 Cookie 前的当前 WebView URL 同源守卫，修正 `currentUrl()` 非空返回值的静态分析问题；推荐备用提示最终为“已通过网页加载推荐”和“重新加载”。此前已经改动的 FRB Dart 只做标准格式化，未增加接口。

本次 13 文件定向分析与完整 Flutter 测试通过。模拟器没有文库8登录会话，正式包的未登录欢迎页已由主代理查看；没有实测确认文库8受限原生首页或真实 WebView 推荐恢复，不能把欢迎页、DOM 夹具和构建成功作为恢复证据。保留上述公网 403 限制。
