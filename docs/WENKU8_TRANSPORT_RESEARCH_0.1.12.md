# 文库8传输恢复可行性研究（0.1.12）

日期：2026-10-03（公共探测记录为 2026-10-02 17:37 UTC）。范围仅为只读工程检查和无凭据公共 HTTP 探测；没有使用账号、密码、Cookie 或 Authorization，没有操作模拟器，也没有保存网页正文。结论供 0.1.12 恢复决策使用，不代表运行恢复。

## 结论

目前**没有发现已公开文档化、可无凭据稳定使用，并且本次实际取得有效数据的 Wenku8 官方 XML/API 读链路**。也没有实测通过的官方 API 可覆盖首页、分类、排行、详情、目录和正文。唯一对旧 Android 接口 `http://app.wenku8.com/android.php` 的无凭据只读候选探测虽然返回 HTTP 200，但内容类型为 `application/octet-stream`、仅 42 字节且响应类别为短 HTML，明确不是 XML；对应 HTTPS 请求未完成 TLS 握手。该 200 不能算 API 成功。

网站 HTML 路径的结果也不支持“只需把 `/index.php?charset=gbk` 改成根路径或调 Accept 即恢复”：根 `/`、`/index.php` 和 `/index.php?charset=gbk` 都返回 HTTP 403 / `text/html; charset=UTF-8`，并归类为 Cloudflare 验证/拦截页面。使用面向文档的 Accept 后仍是 403。分类、排行、详情、目录和正文的公开请求同样为 403。封面 CDN 图片是例外：测试封面返回 200 `image/jpeg`，这只证明图片资源可读，不代表书目和正文链路恢复。

所以现有证据支持继续验证的回退方向是**在站点本身允许加载的同源 Android WebView 会话内读取页面**，且这仍是条件性方案：用户报告 WebView 能显示首页，本报告没有独立操作设备验证；LiteTale 已有约定仅将 WebView 后备用于经过验证的同源首页书目。要恢复完整功能，还必须分别验证并实现分类/排行/详情/目录/章节的同源页面读取；本次证据不能证明这些页面在用户 WebView 中均可加载。不可把首页 fallback、fixture 测试通过、或封面 200 写成完整网络恢复。

## 公共网络探测

探测记录位于 [`build/wenku8-0.1.12/research-public-probes.json`](../build/wenku8-0.1.12/research-public-probes.json)。该记录只保存 URL、方法、状态、Content-Type、字节数和粗略响应类别；不保存响应正文。请求禁用了 Cookie 容器，不带 Cookie/Authorization。根代理提供的 `build/wenku8-0.1.12/public-probe.json` 与 `direct-probe.json` 是其他独立探测的补充记录；根代理反馈 Dalvik、Chrome 及 Edge 浏览器根页仍返回 403/Cloudflare 验证；这里只引用其结论，不重复执行探测。

| 能力 | 实际请求路径 | 本次结果 | 能说明什么 |
|---|---|---|---|
| 首页规范根路径 | `https://www.wenku8.net/` | 403，`text/html; charset=UTF-8`，Cloudflare challenge/block HTML | 根地址在该无凭据 HTTP 客户端下没有返回首页书目。 |
| 显式首页，无查询参数 | `https://www.wenku8.net/index.php` | 403，`text/html; charset=UTF-8` | 显式 PHP 首页没有改善结果。 |
| 显式首页，GBK 参数 | `https://www.wenku8.net/index.php?charset=gbk` | 403，`text/html; charset=UTF-8` | `charset=gbk` 不改变拦截结果。 |
| 文档 Accept 复测 | `https://www.wenku8.net/index.php`，Accept 为 `text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8` | 403，同类型 Cloudflare HTML | 更接近浏览器的 Accept 值本身未解决传输。 |
| 分类 | `/modules/article/tags.php?charset=gbk` | 403，Cloudflare HTML | 分类列表未取得。 |
| 排行 | `/modules/article/toplist.php?sort=allvisit&page=1&charset=gbk` | 403，Cloudflare HTML | 排行列表未取得。 |
| 详情 | `/modules/article/articleinfo.php?id=3492&charset=gbk` | 403，Cloudflare HTML | 详情页未取得。 |
| 目录 | `/modules/article/reader.php?aid=3492&charset=gbk` | 403，Cloudflare HTML | 章节目录未取得。 |
| 正文 | `/novel/3/3492/144956.htm` | 403，Cloudflare HTML | 章节正文未取得。 |
| 封面 | `https://img.wenku8.com/image/3/3492/3492s.jpg` | 200，`image/jpeg`，16,867 bytes | 单个公开封面资源可访问；不能推断详情 API 或正文可访问。 |
| 旧 Android 接口（HTTP） | `POST http://app.wenku8.com/android.php` | 200，`application/octet-stream`，42 bytes；短 HTML，非 XML | 只确认收到一个短非 XML 响应。请求形状参考了公开第三方消费者代码，不是官方协议文档；没有据此认定接口、参数或返回 schema。 |
| 旧 Android 接口（HTTPS） | `POST https://app.wenku8.com/android.php` | TLS/SSL 建连失败，无 HTTP 状态 | 未获得 HTTPS API 响应。 |

之前独立公共探测记录还覆盖多个 UA；根代理另反馈 Edge/Playwright 根页持续显示验证页。所有这些都是公网无凭据观察，不代表特定 Android WebView 的结果。也没有对 Cloudflare challenge 作规避或求解。

## 与当前实现的对应关系

当前 [`rust/src/wenku8/client.rs`](../rust/src/wenku8/client.rs) 将网站主机设为 `https://www.wenku8.net`（第 25 行），Android 接口主机变量为 `http://app.wenku8.com`（第 26 行）。`index()` 目前请求站点根 `/`，并注释说明 `charset` 是显示偏好而不是首页 API 的必需参数；该路径使用 `bookcase_headers()` 的 HTML Accept、`zh-CN`、配置 UA 和根页 Referer（第 164–185、556–602 行）。收到 403 时先访问同域根页与 `login.php`，保留客户端 CookieStore，再只重试一次（第 188–211、566–573 行）。这些请求方式比旧的默认请求头更明确地表示 HTML，但研究探测证明改变根路径/Accept 并未让公共客户端获得页面。

旧的默认头仍是 `image/avif,image/webp,image/apng,image/*,*/*;q=0.8`，`zh-TW`，并默认 Referer 为 `login.php`（第 137–161 行）。这与浏览器文档 Accept 不同，可能影响站端响应协商，但对本次明确发送文档 Accept 的 403 没有解释力。首页 `/` 与带 `charset=gbk` 的 `/index.php` 是不同 URL，但都遭遇相同 403；所以“必须请求旧 URL 参数”没有实测依据。

其余现有 HTML 路径仍是分开的网络能力：详情 `articleinfo.php?id=…&charset=gbk`（第 399–408 行），分类 `tags.php?charset=gbk`（第 743–755 行；分类分页另在第 814 行），榜单 `toplist.php?sort=…&page=…&charset=gbk`（第 1160 行），目录 `reader.php?aid=…&charset=gbk` 和章节 `/novel/{aid/1000}/{aid}/{cid}.htm`（第 1062–1092 行）。Flutter 的 `Wenku8Source` 将 discover、detail、chapter 分别连接到这些 native API（[`lib/sources/source_api.dart`](../lib/sources/source_api.dart)，第 27–46 行）。首页的根路径调整本身不会接管这些详情/目录/正文请求。

`APP_HOST/api.php` 目前只在 `sign()` 中以 POST 调用，负载为 `action=block&do=sign` 的 Base64 request，并附 appver/timestamp（`client.rs` 第 1747–1769 行）。这是签到动作，不是可用的首页、目录或正文读取 API；本研究没有发起该请求。不能把“存在 `api.php`”推论成有公开读接口。

## 关于官方 App XML/API

没有找到可供本项目直接依赖的 Wenku8 官方公开 API 规范，也没有取得能确认为有效 XML/JSON 读数据的无凭据响应。公开的 MewX Android 客户端仓库是第三方客户端，不等同于 Wenku8 官方文档；其 README 称站方曾禁止公开 API。仓库当前 `api-stub` 将 `BASE_URL` 设为 `UNKNOWN`，并说明 stub 方法仅构造参数、stub 网络层不发送请求；书目列表、详情、目录和正文相关方法在此 stub 中返回空值/抛出异常。v1.25 发布说明还记载其 API 因滥用而修改，且预期继续调整。这些第三方一手源码/维护记录支持“存在过客户端私有 API 实现”，但不构成现在可依赖的官方公开契约，也不能从方法名推导参数、key、endpoint 或成功返回结构。

- [MewX Android 客户端 README（固定提交）](https://github.com/MewX/light-novel-library_Wenku8_Android/blob/7cd6a569ca5fb0c12fbc5c25cc8ddc658531fba0/README.md)：第 226 行提到站长禁止公开 API。
- [MewX 客户端公开 API stub（固定提交）](https://github.com/MewX/light-novel-library_Wenku8_Android/blob/7cd6a569ca5fb0c12fbc5c25cc8ddc658531fba0/studio-android/LightNovelLibrary/api-stub/src/main/java/org/mewx/wenku8/api/Wenku8API.java)：`BASE_URL=UNKNOWN` 和 stub 行为见第 665–676 行；详情/目录/正文/列表 builder 见第 761–860 行。
- [MewX 客户端 v1.25 发布说明](https://github.com/MewX/light-novel-library_Wenku8_Android/releases/tag/v1.25)：第 163、169 行说明其服务开销与 API 滥用后修改 API。此为第三方客户端作者的历史记录，非 Wenku8 官方承诺。

本地 [`lib/sources/source_api.dart`](../lib/sources/source_api.dart) 也显示当前集成直接调用 `w8.index()`、`w8.novelInfo()`、`w8.novelReader()` 和 `w8.chapterContent()`，没有现成的官方 XML transport。`APP_HOST/api.php` 的现有代码只实现签到。对参考仓库的审查没有采用、发送或迁入其任何硬编码 Cookie / 会话值；本研究全部网络请求均不含账户凭据。

## 可以尝试的合法传输方向与未决限制

1. **优先在受支持的同源 WebView 页面中继续读页面。** 按项目约定，WebView 应限定在 HTTPS `wenku8.net`/其子域名；不扩大站点 host 白名单，不把站点会话 Cookie 送到第三方代理。用户反馈 Android WebView 可以显示真实首页，这只能作为后备方向的线索。现有约定的 fallback 仅能读取经过验证的同源首页书目。若要恢复旧功能，必须在设备上逐页验证分类、榜单、详情、目录、章节正文及封面资源，然后实现安全、可解析、与来源域绑定的读取；任一页仍被 CF 拦截，就不能宣称该功能恢复。
2. **保留 Rust HTTP 当前明确的首页 HTML 请求作为一次普通访问尝试，但将持续 403 显示为真实网络不可用。** 根路径、查询参数和文档 Accept 都有独立失败证据。不得将更换 UA、重复打初始化 URL、fixture 或缓存结果描述为 CF 拦截已解决。
3. **不要集成未经官方文档化或未实测成功的 `android.php`/`api.php` 读接口。** 目前前者只有非 XML 短响应，后者仅在项目中用于签到。缺少官方 endpoint、鉴权规则、参数 schema、响应样本和稳定性保证。
4. **地址与编码层可以单独处理，但不是访问控制修复。** `/` 是 canonical 根路径，`/index.php` 是显式入口，`charset=gbk` 是传统页面的编码提示。应按真实响应的 Content-Type/页面声明解码；编码解码不能把 Cloudflare 403 转成正文。

当前没有设备级 WebView 页面组的证据，也没有分类/排行/详情/目录/正文的联网成功证据。后续若设备真能加载这些页，应记录只含页面路径、HTTP/导航结果和内容类别的验证信息；不得记录账户页面、Cookie 或完整私人页面。只有所有链路按实际用户端验证成功后，才可据此宣布恢复。

## 本研究边界

没有修改生产代码，没有调用签到/写入操作，没有使用账号或登录态，没有访问/记录账户页面，没有使用或复制参考源码中的硬编码会话，没有操作模拟器，没有尝试绕过 Cloudflare，也没有变更站点 HTTPS host 白名单。测试和 fixture 通过只可说明本地解析或结构逻辑，不能替代上述真实网络验证。