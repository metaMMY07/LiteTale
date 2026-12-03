# 轻书架章节接口与普通 Unicode 正文核验（0.1.11）

日期：2026-10-03（Asia/Taipei）  
结论范围：公开官方客户端源码与当前公开网页；未登录、未调用需要登录的章节接口。

## 结论

目前没有公开官方证据表明 `GetNovelContent` 能通过参数改为返回可直接交给普通 Unicode 字体排版的正文。官方 Flutter 客户端请求章节时传 `Bid`、`SortNum`，可选 `Convert`；共享 SignalR 调用还传 `UseGzip: true`。响应模型把 `Chapter.Content` 当作字符串，同时单独读取 `Chapter.Font`。官方字体仓库直接说明服务端混淆了正文字符，需要配套章节字体才能正确显示，并将 WOFF2 解成引擎字体后注册使用。

因此，`UseGzip` 是响应压缩选项，`Convert` 对应简体／繁体转换设置；公开源码没有显示任何“返回原始 Unicode／不混淆正文”开关。就已验证的官方客户端契约而言，普通宋体或用户导入字体不能仅靠换字体恢复正文的语义字形；必须先取得普通 Unicode 文本，或继续使用章节专用字形映射。不能据此断言私有服务端不存在未公开参数，但目前没有可供产品实现依赖的官方证据。

## 核验依据

| 结论 | 参数或字段、用途 | 官方来源（提交固定为 `fb215742b2f52e082eb62f6dda57f89662e314c8`） |
|---|---|---|
| 官方项目身份及 API 主机 | README 自称轻书架官方 Flutter 客户端；默认 API 主机为 `https://api.lightnovel.life`，SignalR Hub 为 `/hub/api`。 | [README.md L1-L3](https://github.com/LightNovelShelf/Flutter/blob/fb215742b2f52e082eb62f6dda57f89662e314c8/README.md#L1-L3)；[endpoints.dart L8-L18](https://github.com/LightNovelShelf/Flutter/blob/fb215742b2f52e082eb62f6dda57f89662e314c8/lib/data/api/endpoints.dart#L8-L18) |
| 正文请求参数 | `GetNovelContent` 发送 `Bid`、`SortNum`，并只在调用方提供时发送 `Convert`。 | [api_client_catalog.dart L110-L122](https://github.com/LightNovelShelf/Flutter/blob/fb215742b2f52e082eb62f6dda57f89662e314c8/lib/data/api/api_client_catalog.dart#L110-L122) |
| `Convert` 的已见用途 | 官方设置枚举为 `none`、`t2s`、`s2t`；阅读页注释把切换后的缓存称为“繁简换过之后”的正文。这支持它是简繁转换设置，没有证据表明它关闭正文混淆。 | [app_settings.dart L9-L19](https://github.com/LightNovelShelf/Flutter/blob/fb215742b2f52e082eb62f6dda57f89662e314c8/lib/data/settings/app_settings.dart#L9-L19)；[novel_reader_screen.dart L128-L139](https://github.com/LightNovelShelf/Flutter/blob/fb215742b2f52e082eb62f6dda57f89662e314c8/lib/features/reader/novel_reader_screen.dart#L128-L139) |
| `UseGzip` 的用途 | 所有 SignalR API 调用把第二个参数设为 `{'UseGzip': true}`；连接层注释说明这是压缩响应体，与 JSON 中的正文编码／字体映射无关。 | [api_client.dart L74-L83](https://github.com/LightNovelShelf/Flutter/blob/fb215742b2f52e082eb62f6dda57f89662e314c8/lib/data/api/api_client.dart#L74-L83)；[signalr_connection.dart L27-L30](https://github.com/LightNovelShelf/Flutter/blob/fb215742b2f52e082eb62f6dda57f89662e314c8/lib/core/network/signalr_connection.dart#L27-L30) |
| 响应仍携带章节字体 | 模型将 `Chapter.Content` 解为字符串，将 `Chapter.Font` 解为独立可空 URL，没有读取“普通正文”字段或模式标志。 | [novel.dart L32-L47](https://github.com/LightNovelShelf/Flutter/blob/fb215742b2f52e082eb62f6dda57f89662e314c8/lib/data/api/models/novel.dart#L32-L47) |
| 字体承担正文显示映射 | 官方仓库注释明确写明正文字符由服务端混淆，需配套字体才能正确显示；加载器识别 WOFF2 并转换后注册。阅读准备流程先加载 `fontUrl`，再把 `content` 交给正文解析。 | [reader_font_repository.dart L11-L17](https://github.com/LightNovelShelf/Flutter/blob/fb215742b2f52e082eb62f6dda57f89662e314c8/lib/data/repositories/reader_font_repository.dart#L11-L17)；[reader_font_repository.dart L139-L164](https://github.com/LightNovelShelf/Flutter/blob/fb215742b2f52e082eb62f6dda57f89662e314c8/lib/data/repositories/reader_font_repository.dart#L139-L164)；[reader_chapter_prerenderer.dart L151-L168](https://github.com/LightNovelShelf/Flutter/blob/fb215742b2f52e082eb62f6dda57f89662e314c8/lib/features/reader/reader_chapter_prerenderer.dart#L151-L168) |

## 与 LiteTale 当前实现的关系

- [light_novel_shelf_service.dart:117](../lib/services/light_novel_shelf_service.dart#L117) 传 `UseGzip: false`；这与官方客户端 `true` 的差别是传输压缩行为，不能据此推导正文是否为普通 Unicode。
- [light_novel_shelf_source.dart:271](../lib/sources/light_novel_shelf_source.dart#L271) 的章节参数是 `Bid`、`SortNum`；[第 277-300 行](../lib/sources/light_novel_shelf_source.dart#L277) 读取字符串 `Content` 和 `Font`，下载章节字体并将其注册后返回给阅读器。该数据形状与官方模型及阅读流程一致。
- [probe_shelf_font.dart:51](../tools/probe_shelf_font.dart#L51) 同样请求 `Bid`、`SortNum` 并只记录正文字符数及字体位置。此脚本支持可选登录，但本核验未运行脚本，也未使用该登录路径。

## 限制与后续必须验证项

公开 Flutter 源码是官方客户端实现，不是服务器端实现或完整 API 规范。未登录情况下不能验证当前线上 `GetNovelContent` 的实际响应，也不能排除服务器接受未公开的附加参数；因此结论是“没有可验证的官方 Unicode 正文选项”，不是对所有隐藏服务器能力作绝对否定。

要改变这一结论，必须取得下列任一可复核证据：官方服务端处理器／正式 API 文档明确说明可关闭字体混淆并给出参数；或获授权的真实请求中，在同一章节、同一内容位置比较普通正文结果和现有 `Content`，确认返回字符可按正常 Unicode 码点直接排版。参数名不能从 `UseGzip`、`Convert` 或其他客户端猜测。字体恢复算法与设备上的宋体／导入字体验收属于另一项工作，本报告不据此声称它们已经完成。

## 本地抓取

本次公开源码快照保存在 [`build/shelf-unicode-api/`](../build/shelf-unicode-api/)。清单记录仓库、固定提交和抓取日期；快照未经修改。上述 GitHub 链接直接指向相同提交和对应源码行。
