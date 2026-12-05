# 文库8验证码与登录链路审查（0.1.14）

审查基线：分支 `feat/expressive-sources`，版本 `0.1.13+48`。本报告只依据工作区源码和既有 `docs/WENKU8_TRANSPORT_RESEARCH_0.1.12.md`。没有访问网络、模拟器、账号、会话数据库或 cookie 值，没有执行登录或测试。工作区原有改动未动；本报告是本次唯一写入文件。

## 结论

验证码无法显示有几个可复现于代码层的原因：登录状态更新会丢掉已加载的验证码；刷新请求允许并发且完成顺序不受控；服务端响应只按 Content-Type 判成图片，不验证实际字节；失败原因没有显示在登录页。配置文库8镜像时，验证码和登录请求还会错误地发送固定的 www Referer。cookie 存取没有按域、路径和有效期实施匹配，可能造成验证码会话 cookie 漏发、过期 cookie 继续发送或同域 cookie 越界发送。

这些是客户端实现缺陷，不足以证明它们能解释所有 403。既有传输研究已记录无凭据 HTTP 页面返回 403/Cloudflare 页面；此审查没有证据确认验证码端点、Android WebView 或 Cloudflare 验证现在能够恢复。不得把本地 fixture 测试通过描述成联网恢复。

## 已确认问题

### 1. 登录状态更新会清除验证码图片（高）

[auth_cubit.dart](../lib/pages/auth_cubit.dart#L32) 的 `login()` 在开始、成功和失败时都构造全新的 `AuthState`，没有保留 `checkcode` 和 `checkcodeStatus`。登录页按这两个字段决定显示图片还是重试图标：[login_page.dart](../lib/pages/login_page.dart#L207)。因此每次按登录都会立即丢掉图片；请求失败后仍没有图片。此项与“重新登录时验证码图片消失”直接吻合。

**最小修正：** 将登录状态和验证码状态分开更新，或加入明确的 `copyWith`，登录开始/失败时保留现有验证码数据。刷新验证码时才清掉旧验证码。保持现有 200×50 显示框和全宽页面布局。

**可验证测试：** Cubit 测试先加载成功验证码，再触发登录加载态及登录失败，断言图片字节和成功状态仍保留；另断言刷新开始时只将验证码状态切为 loading。

### 2. 验证码刷新与登录可以竞争，旧请求可能覆盖新结果（高）

[auth_cubit.dart](../lib/pages/auth_cubit.dart#L60) 的 `loadCheckcode()` 无请求序号、取消或互斥保护；任何请求完成都会 emit，因此较早发起但较晚完成的结果可以覆盖较新的结果。登录页图片和重试按钮都能触发刷新，而登录按钮只看 `AuthStatus.loading`，没有检查验证码请求是否仍在进行：[login_page.dart](../lib/pages/login_page.dart#L219)、[login_page.dart](../lib/pages/login_page.dart#L269)。验证码输入框也能在刷新中提交。

Rust 的 [client.rs](../rust/src/wenku8/client.rs#L189) 在每次验证码请求中先连续访问首页和登录页，再请求 `checkcode.php`；这些调用共用持久 cookie client，登录 POST 也使用同一 client，相关调用没有链路级串行保护：[client.rs](../rust/src/wenku8/client.rs#L216)、[client.rs](../rust/src/wenku8/client.rs#L270)。由此可以确认客户端存在竞态；“站点一定会使旧验证码失效”则没有当前证据，不能当作已确认的服务端行为。

**最小修正：** 对 Flutter 刷新加递增请求序号，只接纳最新请求结果；刷新期间禁用登录，并清空已输入验证码。Rust 侧串行化验证码的初始化与抓图过程，避免两次初始化/抓图交错。刷新和登录 POST 不应同时进行；不要在用户输入期间无提示地再次初始化 session。

**可验证测试：** 用可控 Future 反向完成两次刷新，确认只显示最后一次发起的结果；确认验证码加载中不能提交。用本地 HTTP fixture 记录并发请求顺序，断言初始化与 `checkcode.php` 成组执行。此测试只能验证客户端顺序，不能证明站点的验证码失效规则。

### 3. 图片响应缺少字节签名和解码校验（高）

[client.rs](../rust/src/wenku8/client.rs#L236) 读取状态和 Content-Type 后，仅在成功状态且 Content-Type 以 `image/` 开头时返回任意 body：[client.rs](../rust/src/wenku8/client.rs#L247)。没有检查 body 是否为空、是否与 PNG/JPEG/GIF 等格式签名相符，也没有确认图片能解码。[login_page.dart](../lib/pages/login_page.dart#L223) 的 `Image.memory` 没有 `errorBuilder`。所以服务端即使返回 200、`image/*`，若字节是 HTML、截断图片或空体，状态也会被记成 success，界面无法给出有用反馈。

**最小修正：** 返回前验证非空、实际格式和可解码性；Flutter 图片部件提供错误占位及重试入口。只接受站点真实验证码使用且客户端支持的栅格格式，不要因 Content-Type 声明而信任 body。

**可验证测试：** Rust 单元测试覆盖有效图片、错误格式声明配 HTML、截断图片和空 body；Widget 测试注入不可解码字节，确认显示可见的失败/重试状态。测试图片来自本地固定 fixture，不代表在线接口成功。

### 4. 登录页没有呈现验证码失败原因（中）

[auth_cubit.dart](../lib/pages/auth_cubit.dart#L74) 捕获抓图异常后把错误替换成通用文案；登录页的 listener 只处理 `AuthStatus.error`：[login_page.dart](../lib/pages/login_page.dart#L95)。验证码失败状态只是显示一个破图图标，没有显示 `errorMessage` 或状态：[login_page.dart](../lib/pages/login_page.dart#L230)。因此即使 Rust 给出 403、Content-Type 或网络错误，用户仍只看到无说明的图标。

此外，Rust 的 [client.rs](../rust/src/wenku8/client.rs#L199) 忽略首页和登录页初始化请求的响应与错误，并始终返回 Ok；验证码 endpoint 才是唯一可能暴露错误的位置。这会丢掉 session 初始化是否成功的诊断信息。

同一成功分支还在 [auth_cubit.dart](../lib/pages/auth_cubit.dart#L73) 将完整验证码字节数组写到控制台。该输出既不解释图片渲染问题，也会制造大量无用日志；应删除原始字节日志，只保留安全的状态类别和长度。

**最小修正：** 将验证码错误独立于登录错误保存；在原验证码区域显示安全的类别化信息（例如 HTTP 状态、非图片响应、网络不可达），保留重试。不要把完整响应正文、账号或 cookie 写入 UI/日志。初始化请求可记录状态类别并供抓图错误使用，但不要把 HTML 正文加入异常。

**可验证测试：** Cubit/UI 测试分别模拟 403、非图片 200、超时，确认错误类别可见、重试可用且登录错误 listener 不重复触发。fixture 不得被写成 CF 已解除。

### 5. 镜像 host 下 Referer 固定指向默认 www 主机（中）

[client.rs](../rust/src/wenku8/client.rs#L137) 的 `default_headers_sync()` 将 Referer 固定成 `https://www.wenku8.net/login.php`。验证码请求使用该 helper：[client.rs](../rust/src/wenku8/client.rs#L221)，登录 POST 也使用它：[client.rs](../rust/src/wenku8/client.rs#L280)。但配置 host 可为 HTTPS 的 `wenku8.net` 根域或其任一子域；同文件的 `init_session()` 已经按配置 host 生成 Referer。默认 `www.wenku8.net` 时没有此差异；配置其他受支持 host 时，请求目标和 Referer 不一致，可能影响镜像侧 session/防伪校验。

**最小修正：** 为验证码和登录请求按当前配置 host 构造登录页 Referer；保留既有 HTTPS、域名和端口验证，不扩大允许域名。

**可验证测试：** 对默认 host 和一个受支持子域分别构造请求，断言 checkcode/login 的 Referer 与 request host 相同，并断言非 HTTPS、外部域名、非 443 端口仍被现有校验拒绝。不要用真实账号验证。

### 6. Cookie 保存了范围属性，发送时却完全忽略（高）

[cookie_store.rs](../rust/src/database/entities/cookie/cookie_store.rs#L15) 保存 Domain、Path、Expires、Secure；读取时把任意 wenku8 子域映射为 `www.wenku8.net` 后，用数据库的精确域名相等查询：[cookie_store.rs](../rust/src/database/entities/cookie/cookie_store.rs#L39)、[cookie.rs](../rust/src/database/entities/cookie/cookie.rs#L28)。因此保存为根域或其他子域的 cookie 与 `www.wenku8.net` 不匹配时会漏发，而 `www` 的 cookie 又会被映射后发给所有文库8子域。

读出后只用 `Cookie::new(name, value)` 重建 cookie，最终把所有匹配数据库行直接拼到请求头：[cookie_store.rs](../rust/src/database/entities/cookie/cookie_store.rs#L47)、[cookie_store.rs](../rust/src/database/entities/cookie/cookie_store.rs#L68)。发送前没有按请求 host/domain、path、有效期或 Secure 过滤；数据库主键和更新查找也只有 Domain + Name，未把 Path 纳入身份：[cookie.rs](../rust/src/database/entities/cookie/cookie.rs#L8)、[cookie.rs](../rust/src/database/entities/cookie/cookie.rs#L36)。过期 cookie 可继续发，Max-Age 删除语义也未见处理。这里能确认实现忽略范围属性；当前设备里具体有哪些 cookie、站点依赖哪一个，未检查也未知。

[wenku8.rs](../rust/src/api/wenku8.rs#L44) 的 WebView cookie 字符串固定只查 `www.wenku8.net`。验证码 fallback 的 [wenku8_verification_page.dart](../lib/widgets/wenku8_verification_page.dart#L76) 再把每个 cookie 统一写成 `domain=.wenku8.net; path=/`，同样丢弃原始属性并扩大作用域。页面只会向校验过的 Wenku8 host 注入，但仍可能改变 cookie 语义。不要放宽域名校验，也不要读取、打印或复制真实 cookie 值。

**最小修正：** 按 cookie 规范匹配 host-only 与 Domain cookie；仅发送 host/domain、Path、有效期和 Secure 均符合当前 HTTPS URL 的项。处理过期/Max-Age 删除，并用 Domain + Path + Name 标识同名路径 cookie。WebView bridge 若必须同步，只传输当前 host 可用且允许注入的 cookie，并保留或明确拒绝无法保留的范围属性；不得将任意子域会话汇总后扩展为根域 cookie。

**可验证测试：** 通过内存存储测试 host-only、父域 Domain、兄弟子域、不同 Path、过期、Secure 和 Max-Age=0；对每个目标 URL 断言只有合规 cookie 被发送。另测不同 Path 的同名 cookie 不互相覆盖，WebView 只得到所需 cookie 元数据/头部。测试断言不要打印值。

## 缓存与未决项

`source_api.dart` 只是把登录/下载验证码方法从 Rust bridge 暴露给 Cubit；`downloadCheckcode()` 直接调用 `CLIENT.checkcode()`，没有应用级缓存包装。验证码 URL 带随机 query 参数：[client.rs](../rust/src/wenku8/client.rs#L216)，Flutter 侧也没有验证码磁盘缓存。因此目前没有证据指向应用缓存复用了旧图片；上游是否忽略 query 或另行缓存，未联网检查，仍未知。

现有 [client.rs](../rust/src/wenku8/client.rs#L215) 只将带特定文本标志的 HTML 归类为 Cloudflare challenge；其他 403/HTML 会成为通用失败类别。既有传输报告证明公共 native HTTP 页面受 403/Cloudflare 拦截，但没有证明验证码图片 endpoint 当前响应是什么，也没有证明同源 WebView 能加载验证码页面。恢复方案和服务端验证码行为均属未知，必须另有合规、真实设备证据后才能下结论；本审查没有运行或建议绕过挑战。

## 复核范围与建议顺序

最小修复顺序建议为：先分离 Auth/Captcha 状态并保护刷新请求顺序；再校验图片字节并显示错误原因；之后修正动态 Referer 和 cookie 范围匹配。修复应保留当前登录页布局、全宽操作页、验证码尺寸和 Wenku8 host 校验。完成后用本地 fake transport / fixture 验证客户端行为；这些检查通过只证明实现逻辑正确，不能代替真实在线恢复验证。



## 本轮实现与验证

按审查建议完成 AuthCubit 范围内的修正：`AuthState.copyWith` 默认保留登录身份、验证码及两类独立错误；登录进入 loading/成功/失败时不丢验证码，提交账号名会保留在状态中。验证码加载错误使用 `checkcodeErrorMessage`，对 HTTP 403、`cf_challenge` 与中文“站点验证”统一给出站点验证提示，对“验证码已过期”提示刷新，对网络类错误提示检查网络并重试；不透传异常正文。`init()` 的登录状态读取异常安全地转为未登录，不抛出原始异常。

为 `login`、`preLoginState`、`downloadCheckcode` 增加了构造时可选的函数注入，默认仍调用既有 source API。登录中不启动验证码刷新，验证码刷新中不提交登录；刷新采用 generation，init/login/logout/close 使用 auth ticket 作废迟到结果；所有异步 emit 都先检查 Cubit 是否关闭。移除了验证码原始字节和堆栈打印。没有改 LoginPage、source_api、Rust client 或 WebView。

新增 `test/auth_cubit_test.dart`：覆盖 `copyWith` 保留/清空字段、CRC 正确的一像素 PNG 解码、验证码保留、重复登录和互相冲突操作抑制、乱序刷新、init 晚回不覆盖新登录、logout/init/close 后迟到结果、HTTP 403/CF/中文站点验证/过期/网络错误分类，以及 `preLoginState` 异常不泄露原始内容。

验证命令：`flutter test --no-pub test/auth_cubit_test.dart`（`PUB_CACHE=D:\CodexToolchains\pub-cache`，Flutter 3.29.3）。结果：12 项全部通过；没有执行 pub get、全量测试、真实登录、网络请求或 APK 构建。测试只验证客户端逻辑，不构成验证码在线可用或 Cloudflare 已恢复的证据。
