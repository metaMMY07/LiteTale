# Luna 工程交接（0.1.14+49）

日期：2026-10-03  
工程：`D:\Projects\LiteTale`，分支记录为 `feat/expressive-sources`。当前工作区包含既有修改，请保留全部工作；本交接仅记录模块位置、验证证据和待办。

## 当前交付状态

- 最终版本 `0.1.14+49` 已重建、校验并在 Android 35 模拟器覆盖安装，保留应用数据。产物在 `D:/Projects/LiteTale/build/releases/0.1.14/`。ARM64 versionCode `2049`、SHA-256 `149cedc82f2b22600abc082e35617944a90f629505cf9e279bea12a0faeebbbb`；x86_64 versionCode `4049`、SHA-256 `1056ba048531f8b84db4469398f87896c9d00aeef36d3082fa44ef4871c138d9`。设备安装摘要与最终 x86_64 包一致。
- 根代理已在真实 Android 上检查文库8首页、键盘搜索与结果、无结果搜索、分类、排行、完结列表、详情和双页正文，并亲自看过截图。完整读取矩阵在前次同版本包完成；最终重建唯一新增生产修改是“我的”设置入口描述变为“显示、阅读与更新”，随后补充 9 项页面回归，并复验最终包的验证码、登录、来源切换与首页。这些具体读取结果不代表全部原生接口已恢复。
- 登录与来源往返最终验收已通过：文库8 → 轻小说百科，保存来源后重启；再切回文库8并重启，仍有已保存登录且首页加载真实书单，没有额外登录 POST。记录在 `device-checks.json` 的 `sourceSwitch`，关联最终包摘要。
- 排查中的两次“未登录”由 QA 误点退出造成：子串“当前书源”也命中了“退出当前书源”。现脚本按完整字段行查找、点击下拉箭头并等待确认选项；不能再把误退出记录解释为生产来源切换丢失会话。详见诊断报告的根代理后续章节。历史账号记录仅保存状态，不含凭据。
- 设置页正文分组为“显示、更新、关于”，不包含“数据”；首页“选择书源”直达“书源与账号”。整行卡片和旧阅读／字体／图标实现保留。

## 核心模块和约束

| 模块 | 文件 | 交接要点 |
| --- | --- | --- |
| 浏览器会话与请求调度 | `lib/services/wenku8_browser.dart` | `Wenku8BrowserSession` 管理 WebView 端会话、host 标记、验证码传输及页面请求；所有浏览器 GET 经 `_serial()` 排队，页面读取后回到 `about:blank`。默认请求走原生 API；浏览器模式启用时使用浏览器，或在明确可回退的原生网络错误后使用浏览器。单次页面超时为 18 秒。 |
| DOM 抽取与校验 | `lib/utils/wenku8_read_dom.dart` | 仅从配置同源页面抽取有界结构化数据，支持 `detail`、`reader`、`chapter`、`tags`、`list`。解析器校验 HTTPS host、落地 URL、页面路由、请求书号、查询参数和字段长度；不序列化整页 HTML、Cookie、表单或账号区域。 |
| 登录状态 | `lib/pages/auth_cubit.dart` | 订阅浏览器会话失效事件。浏览器确认当前 host 的页面 GET 跳到 `login.php` 后清登录标记并发事件；Cubit 重查 `preLoginState()`，得到 false 或异常后才切成未登录。普通网络错误和站点挑战不触发该失效事件。启动时浏览器模式的状态检查使用本地 host 标记，不等同于实时 Cookie 验证。 |
| 来源隔离和发现页 | `lib/pages/home/index_page.dart`、`lib/sources/book_source.dart`、`lib/sources/source_api.dart` | `activeSource` 决定发现页/搜索等所用书源；书籍详情、章节和图片则按书籍 ID 前缀回到所属书源。保持一次一个来源，不混用书架、搜索历史和阅读历史。`lnovel` / `lnv:` 是免登录公开书源，目录查找繁体书名，不是站端全文搜索。Wenku8 未登录时发现页显示访客入口。 |
| 设置 | `lib/settings/settings_page.dart`、`lib/settings/source_settings_page.dart`、`lib/widgets/source_settings.dart` | 主设置分组顺序为显示、更新、关于；整组“数据”已移除。镜像 host 只支持 HTTPS `wenku8.net` 或其子域名根地址，不能放宽成任意主机。书源/账号切换在来源设置卡片中。 |

### 登录、验证码与会话持久化

浏览器验证码加载时会绑定产图 host 与传输方式。登录提交只能沿用该验证码对应的传输；若 host 或验证码代次变化会拒绝提交。浏览器登录脚本要求当前页面和表单 action 都是配置 host 的 `/login.php`，表单必须是 POST。程序发起一次表单 POST，不会自动重试。脚本只在站点实际提供的 `usecookie` 选项里选有效持久值，不伪造不存在的选项。

仅当提交后的页面同源、`ready == true` 且检测为已认证，才调用 `persistSession()`；Android 实现等待 `CookieManager.flush()` 后写入当前 host 的浏览器登录标记。凭据与 Cookie 不从 WebView 取出或记录。可见站点页面的接纳也要求配置同源和正常就绪页面。

请保留登录状态边界：确认同源 GET 跳转到 `login.php` 才清 marker 并通知 Cubit；短暂传输错误或 challenge 不得被当作登出。marker 只表示本地保存的 host 状态，不能单独证明服务器 Cookie 当前仍有效。本次最终验收同时检查了登录状态与重启后的真实首页书单。

### 读取解析边界

DOM 结果是带 `url/kind/aid/challenge/data` 的窄 envelope。解析器要求 `loadedUrl` 与脚本返回 URL 一致，并按 `kind` 校验允许路由及请求书号。限制包括总 payload 512 KiB、章节文本 384 KiB、简介 48 KiB、URL 2,048 字符、200 卷、10,000 章、128 个标签组、每组 500 标签和 500 条列表记录。无有效数据、挑战/登录页、错误书号、未知 key、异常路由或超限数据均失败关闭。

搜索和标签查询保留 legacy GBK 百分编码字节，不能按 UTF-8 解码旧参数。搜索单本重定向只在原始查询通过校验、最终页面为同源且精确匹配 `/book/<aid>.htm`、无 query/fragment 时转为详情解析；其他列表重定向不套用该例外。页面布局变化应先补本地 fixture，再更改选择器。

这些浏览器路径是经验证的备用读取面，不表示 Wenku8 原生接口全部恢复。历史原生请求仍有 HTTP 403 和缺失夹具等失败；封面请求或浏览器 fixture 通过也不能作为“全站 API 已恢复”的证据。逐项说明实际使用的原生或浏览器路径。

## 验证记录

以下为已有证据，本交接编写过程没有重跑测试、构建或设备流程：

- Flutter 全量：229 项通过，2 项可选联网测试跳过。日志：`build/wenku8-0.1.14/flutter-all-tests-delivery.log`。
- 13 个生产/测试文件定向 analyze：无问题。日志：`build/wenku8-0.1.14/delivery-analyze.log`。
- 末次入口文案修改：9 项页面回归通过，两个文件分析无问题。日志：`final-ui-copy-tests.log`、`final-ui-copy-analyze.log`。
- Rust 离线测试：25 项通过。日志：`build/wenku8-0.1.14/rust-offline-tests.log`。
- 较早 Rust 全量：27 通过、19 失败、1 忽略；包含网络 HTTP 403 和找不到文件的测试夹具错误，不能用来宣称全量 Rust 联网测试通过。日志：`build/wenku8-0.1.14/rust-all-tests.log`。
- 最终构建 240.3 秒；ZIP、版本、ABI、签名、16 KB ZIP/ELF 对齐通过。日志：`delivery-apk-build.log`、`delivery-apk-verification.log`；安装记录 `build/releases/0.1.14/installed-final.json`。
- 设备和截图：`docs/qa/0.1.14/device-checks.json`、`device-checks.md`。根代理亲自验收读取和最终来源往返截图；最终截图文件名带 `delivery` 或 `final`，历史失败保留并附解释。登录事件监测仅记录请求种类和方法，最后一次正常登录为 1 POST + 首页 GET，没有 Cookie、凭据、原始 URL／查询或账号 DOM。
- 更完整的 DOM 解析、浏览器状态与集成边界见 `docs/WENKU8_READ_DOM_HANDOFF_0.1.14.md`、`docs/WENKU8_FINAL_INTEGRATION_REVIEW_0.1.14.md`、`docs/WENKU8_SESSION_PERSISTENCE_REVIEW_0.1.14.md`。关于来源切换排查参见 `docs/WENKU8_SOURCE_SWITCH_DIAGNOSIS_0.1.14.md`；初始审查不是本次真实设备根因结论。

## 后续工作边界

- 账户资料、评论和离线下载仍有原生接口路径，本轮未完整验证；不能把读取备用扩大解释为这些接口也恢复。
- Windows WebView2、实际 ARM64 设备、真实 120 Hz 性能不在本次设备验收范围；ARM64 包仅完成构建和静态校验。
- 工作区所有既有修改保留，没有 reset/clean、批量删除、提交或发布。测试后恢复原显示配置与轻小说百科书源，保留本次正常登录会话。
- 下一轮如有站点变动，以配置同源、正常验证码／登录和最小字段解析继续排查；不要放宽 host 或导出网页会话来绕过站点验证。最终发布说明见 `docs/releases/0.1.14.md`。

本任务没有可调用的 `ask_dsh` 工具，因此没有 DSH handoff、交接记录或“桥复核”；上面的测试与设备状态分别来自已有日志、磁盘记录及根代理提供的最新说明，不冒充桥验收。
