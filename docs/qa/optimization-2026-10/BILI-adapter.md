# 哔哩轻小说 API 适配器桥复核

> 最终整合补注：下文保留各次桥测试的当时结果。root最终交付为0.1.18+55，“哔哩轻小说（试用）”已接线并安装复核，但API原文重复未修复；上游源码复核见BILI-upstream-parser-review.md，最终336项全量、安装验证、单次force刷新超时及具体UI限制以INTEGRATION.md为准。

日期：2026-10-13  
工作目录：`D:/Projects/LiteTale`  
API origin：`https://lnovel.animes.garden`  
上游模型/路由固定提交：[yjl9903/lnovel@3cfe39a80621fea4ee2ec3384ee631ec793b9a42](https://github.com/yjl9903/lnovel/commit/3cfe39a80621fea4ee2ec3384ee631ec793b9a42)

## 实际文件与行为

- `lib/sources/bili_api_source.dart`：新增 `BiliApiSource implements BookSource`。来源标识为 `SourceId.bili`，书籍 ID 为 `bili:<nid>`，章节 ID 为 `bili:<nid>:<cid>`，分卷 ID 为 `bili:<nid>:vol:<vid>`。旧 `lnovel` / `lnv:` 身份没有复用。
- `test/bili_api_source_test.dart`：新增基于注入式 `http.Client` 的定向离线测试；另有默认跳过的在线样本测试。
- `docs/qa/optimization-2026-10/BILI-adapter.md`：本桥复核记录。

`discover()` 标记“哔哩轻小说 · 周点击榜”。公开 `listPage(int page)` 始终请求真实 `/api/bili/top/weekvisit?page=N`，页码限制为 1–100；当分页对象有 `total` 时使用该值，没有时按上游当前页字段与实测每页 30 条推断是否还有下一页。`search()` 只按书名筛选调用者请求的榜单页；作者查找抛出明确的 `UnsupportedError`。固定提交没有关键词搜索路由，因此这不是全站搜索。

`detail()` 先校验作品 ID 与详情响应的 `nid`，再并发请求其分卷目录；并发数最多 3，最终按作品详情给出的卷顺序整理。作品最多 80 卷、合计最多 10,000 章，超限明确失败；全卷没有任何章节时明确报“作品目录尚未就绪”，不返回空目录成功。卷和章都逐项校验 `nid` / `vid`，不会把其他作品的目录混入结果。作品标签只有精确匹配明确的连载 / 完结状态时才映射到对应状态，其他标签组合显示“未知”。`chapter()` 在网络前校验书籍与章节 ID 中的 `nid` 一致，并核对响应 `nid` / `cid`。

请求策略为每个 HTTP 请求最多 10 秒（含响应体读取）、每个响应最多 2 MiB、目录展开总计 30 秒、最多跟随 3 次同 API origin 重定向，不重试。list / chapter 操作的硬总期限为 `requestTimeout × (maxRedirects + 1)`，默认 40 秒；它与整个 `run(session)` 竞速，因此即使流取消本身永不结束，公开 Future 仍会超时并进入 `finally` 关闭自建 client。只发匿名 GET；错误信息不带响应正文。测试注入的 client 由调用方管理。API URL 只由固定 origin 与校验后的数字 ID 构造，不使用返回对象中的链接作为 API 目的地。

章节 HTML 在进入 `readerTextFromHtml()` 前移除脚本、样式、iframe、表单及主动内容节点；仅保留无凭据 HTTP(S) 图片，允许将相对图片地址解析到固定 API origin，并把接口单列返回的图片补入 HTML。正文和图片统一通过现有 helper 转成 reader 文本与 `<!--image-->URL<!--image-->` marker。

## 验收结果

离线测试覆盖了榜单真实分页参数、稳定 ID 与页内书名匹配、作者搜索拒绝、分卷顺序及最大 3 并发、正文与图片 marker、安全属性和 scheme 清理、错书章节 ID、HTTP 503 且不泄露响应正文、坏 JSON、响应体超限、请求发送/响应体超时、80 卷和 10,000 章超限、明示状态映射与未知状态、无章节错误、超时内卡住的响应流取消仍可返回且注入 client 可继续使用，以及跨源重定向阻断和同源 3 跳限制。

可选在线测试现已扩展为整条链路：先请求真实榜单第 1 页，有下一页时请求第 2 页；再请求作品 `4649` 的详情及五卷，最后验证从此前真实目录样本确定的普通文本章 `274118`（“【第一话】 掷骰子问题（Day176）”）和插图章 `274117`。测试不打印或保存章节正文和图片 URL。最终两次尝试都在第一页 GET 达到 10 秒单请求时限，未进入第 2 页、作品详情或章节校验；该完整在线链路没有通过，未宣称通过。

## 执行命令与结果

工作目录均为 `D:/Projects/LiteTale`，Flutter 使用 `D:/CodexToolchains/flutter-3.29.3/flutter/bin/flutter.bat`，命令前设置 `PUB_CACHE=D:/CodexToolchains/pub-cache`。

- `dart format lib/sources/bili_api_source.dart test/bili_api_source_test.dart`：完成；最终复核为 0 个文件需格式化。
- `flutter test test/bili_api_source_test.dart`：通过，10 项离线测试通过；1 项在线测试按默认设置跳过。
- `flutter analyze lib/sources/bili_api_source.dart test/bili_api_source_test.dart`：通过，`No issues found!`。
- `flutter test --dart-define=BILI_API_ONLINE=true test/bili_api_source_test.dart`：尝试 1 失败，尝试 2（`--plain-name 'optional live sample covers ranking pages, all volumes, prose, and illustrations'`）失败；两次均由 `/api/bili/top/weekvisit?page=1` 触发中文单请求超时。每次运行中的 10 项离线用例先通过；在线用例没有继续到详情 / 正文。没有重跑之前 12 个匿名 API 探测。
- 完整终端输出（包括失败、最终离线套件及分析结果）：`D:/Projects/LiteTale/build/optimization-2026-10/bili-adapter-final.log`。

## 失败、未测与风险

最终结果为 11 个测试定义：离线运行 10 通过、在线用例跳过；启用在线时，10 个离线用例通过，但完整在线用例因榜单第一页请求超时失败。静态分析通过。两次失败均未到达第 2 页、`detail('bili:4649')` 或章节断言；线上五卷详情、普通正文和插图的最终完整链路仍未测成。80 卷 / 10,000 章边界通过确定性 MockClient 覆盖。未把正文写入探测文件或报告。

前序 `BILI-API-probe.md` 记录了六个路由当时的匿名 HTTP 200；本次适配器完整链路又在周点击榜第一页超时，说明在线可用性会波动。服务字段、排名内容和图片 URL 也可能变化。上游详情 / 卷 / 章 GET 在服务端缓存未命中时可能启动后台刷新；本适配器自身只发有限匿名 GET，不保证上游实现没有读请求附带工作。

## 主代理需复核项

主代理已回告共享接线完成：新增 `SourceId.bili` 与 `bili:` 前缀识别，注册 `source_api.biliSource`，UI 使用 `listPage(number)` 展示公开榜单分页，并将分类搜索标成不支持。以上共享文件由主代理负责，本子任务没有修改它们。

最终集成复核仍需确认：

1. 书籍详情与章节读取都通过 `source_api.biliSource` 路由，章节与下载路径保留 `bili:<nid>:<cid>` 编号。
2. 首页 / 搜索文案明确是公开榜单逐页匹配，作者搜索保持不支持；周点击榜块名称能在发现页辨认。
3. 多卷目录可在详情 UI 中展开，正文 reader 保留图片 marker；图片请求由主代理既有图片流程处理。
4. 主代理执行共享接线后的应用级测试和最终 APK QA；版本仍按其回告递增到 `0.1.18+54`。本子任务未改版本、打包配置或正式 `assets/book_sources`。

## Re:从零开始的异世界生活序章结构复核（2026-10-13）

为核对 Android reader 中 `Re:从零开始的异世界生活` 序章重复、错序的现象，本次只发了四次匿名 GET，均使用每次最多 15 秒的时限和无正文输出摘要：榜单第 1 页命中作品 `nid=2139`（HTTP 200，1.45 秒）；详情给出首卷 `vid=76672`（HTTP 200，1.24 秒）；首卷目录将 `序章『开始的余温』` 映射到 `cid=76673`（卷请求 HTTP 200，0.74 秒）；章节请求 HTTP 200，0.45 秒。没有重跑此前 FlutterTest 在线链路，也没有操作模拟器。

章节接口的 `content` 为 1,349 字符。仅在内存中解析后，结构摘要显示共有 46 个顶层/唯一标签类型的纯 `<p>` 段落；没有 class、style 属性、style 块、hidden / aria-hidden 标记、嵌套元素或图片。API 原始响应中已经有 10 组重复段落签名；哈希、字符长度、标签和请求摘要保存在 `D:/Projects/LiteTale/build/optimization-2026-10/bili-probes/re-prologue-structure.json`，没有保存章节正文或原始 HTML。

因此当前复现不到“清除 class/style 使隐藏节点显现”的结构证据：这些段落在 `BiliApiSource` 清理 HTML 之前已经是裸 `<p>`，没有可供适配器判定删除或重排的隐藏标记。不能以全局去重或猜测顺序修补，因为这也会删掉可能真实存在的重复对话。此次没有改 `lib/sources/bili_api_source.dart`。新离线用例使用虚构短句构成相同的无属性重复 `<p>` 结构，验证适配器保留上游段落的原顺序，不包含任何真实章节句子。

上游固定提交仍为 `3cfe39a80621fea4ee2ec3384ee631ec793b9a42`；本次四个 GET 预算已用于公开 API 的榜单、详情、卷和章，因此没有再向 GitHub 发起请求读取上游 HTML 解析源码。该源码对照仍未完成，本节不声称验证了上游是否另有还原逻辑。当前 API 内容本身已经带重复，但没有足够结构信息证明预期正确顺序。

本次实际文件与复核：

- `D:/Projects/LiteTale/test/bili_api_source_test.dart`：增加一个结构性离线回归，覆盖 API 给出无标记重复 `<p>` 时保留其顺序。
- `D:/Projects/LiteTale/build/optimization-2026-10/bili-probes/inspect_re_prologue.dart`：四请求有界探针；响应体只用于内存中的结构统计。
- `D:/Projects/LiteTale/build/optimization-2026-10/bili-probes/re-prologue-structure.json`：匿名结构摘要，不含正文。
- `D:/Projects/LiteTale/build/optimization-2026-10/bili-adapter-prologue-regression.log`：本次定向离线测试与静态分析输出。
- `dart run build/optimization-2026-10/bili-probes/inspect_re_prologue.dart`：四次 HTTP 200，未保存或打印正文。
- `flutter test test/bili_api_source_test.dart`：11 项离线用例通过，1 项可选在线用例跳过；总计 12 项测试定义。
- `flutter analyze lib/sources/bili_api_source.dart test/bili_api_source_test.dart`：通过，`No issues found!`。
- 未运行新的 FlutterTest 在线用例，避免重复已知首请求超时，也遵守本次四次 API GET 上限。没有证据支持安全的生产代码修复；Android reader 中的重复段落仍未解决，需上游解析源码或可恢复的源数据线索后再定。
