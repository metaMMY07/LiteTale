# Bili 验证接线最终只读复核

复核日期：2026-10-14。未改源码。

## 结论

上次提出的两处服务缺口已修正：章节探针现在在检查 readyState 与正文节点之前检查挑战标题和 `#challenge-*` 标记；文档缓存只对 `/novel/<nid>/catalog` 的 `www.bilinovel.net` 与 `www.linovelib.com` 建立别名，其他路径保留实际 host。Bili 异常在首页、搜索、书架目录、详情和两种阅读器中均能到达 `BiliRecoveryButton`，恢复回调也使用当前书、章或查询。

仍发现一个明确缺口：**ReaderCubit、HtmlReaderCubit、NovelInfoCubit 没有在异步请求完成时检查 Bili 来源/版本是否仍匹配，可能提交旧成功或旧失败。** 这不影响恢复按钮自身拒绝过期验证结果，但会使页面状态被过期请求覆盖。

## 具体缺口：Reader/HtmlReader/NovelInfo 未丢弃过期状态

- [reader_cubit.dart](D:/Projects/LiteTale/lib/pages/novel/reader_cubit.dart:95) 的 `loadChapter` 捕获 `sourceRevision`，但读完章节后只检查 `_closing`、`isClosed` 和 `_request`（约 110 行），没有核对 active source/revision；因此请求期间切换书源或使 revision 变化后，旧内容仍可在约 150–163 行发出 `ReaderLoaded`。`reloadCurrentPage` 也只检查请求编号（约 201 行），随后可用旧请求内容发出 `ReaderLoaded`。
- 同文件的失败路径（约 165–176、246–257 行）只在计算 `cause` 时检查当前 source/revision；即使不匹配，仍会发出 `ReaderError`，只是 cause 变成 null。也就是说旧错误没有触发验证按钮，但仍覆盖当前界面。
- [html_reader_cubit.dart](D:/Projects/LiteTale/lib/pages/novel/html_reader_cubit.dart:210) 的 `current()`（约 217–225 行）只检查关闭状态、请求编号和账号 session。读完后旧成功仍可在约 254–267 行发出 `HtmlReaderLoaded`；catch（约 268–274 行）同样只把 cause 置空，仍发出旧 `HtmlReaderError`。
- [novel_info_cubit.dart](D:/Projects/LiteTale/lib/pages/novel/novel_info_cubit.dart:43) 仅按 `_loadGeneration` 保护三个连续请求。成功只在约 52 行检查 generation，旧详情仍可在 54–60 行发出 `NovelInfoLoaded`；失败只在约 62 行检查 generation，约 63–73 行虽按 source/revision 清除 cause，仍会发出旧 `NovelInfoError`。

可复现的代码级时序是：启动一个延迟的 Bili 请求，在请求完成前改变当前书源或 revision，然后让旧请求分别成功/失败。成功路径仍会 emit 旧的 Loaded，失败路径仍会 emit 旧的 Error。`readerSessionGeneration` 对 Bili 固定返回 0（[source_api.dart](D:/Projects/LiteTale/lib/sources/source_api.dart:48)），不能代替来源版本校验。当前 `selectSource` 更新 `activeSource`，但不递增 `sourceRevision`（约 303–308 行），因此需要在 Bili 请求的完成条件里显式检查其捕获的 source 与 revision；若还要覆盖 source 离开后又切回的时序，应使用切源事件/单调请求代数使旧请求失效。

## 其余接线与目标复核

- **typed cause 传递：** `RecommendCubit` 把当前请求异常放入 `RecommendError.cause`，页面传给恢复按钮；Reader、HtmlReader、NovelInfo 的错误状态保留可选 `cause`；Search 和 ShelfCatalog 保留异常对象本身。对应页面均传 `BiliRecoveryButton(error: ...)`。cause 在 Cubit 的 source/revision 条件满足时能保留 `BiliSiteVerificationRequired`，不满足时会被置空。
- **首页、搜索与书架目录的过期保护：** 首页 `RecommendCubit.load` 通过 generation、active source 和 revision 的 `current()` 守卫，成功和失败 emit 前都会检查（[recommend_cubit.dart](D:/Projects/LiteTale/lib/pages/home/recommend_cubit.dart:66)，约 70–74、81–92 行）。搜索页监听 `activeSource` 与 `sourceRevision`，变化时清空错误并递增请求序号；结果与异常都核对序号（[search_page.dart](D:/Projects/LiteTale/lib/pages/search_page.dart:55)，约 71–80、119–153 行）。搜索输入或类型改变会重置请求；下一页恢复调用 `_search(more: true)`，该方法要求关键词和类型仍与已提交查询一致。书架目录使用请求号、active source 和 revision 检查 Bili 成功/失败，并用 `_errorMore` 重试同一页（[shelf_catalog_page.dart](D:/Projects/LiteTale/lib/pages/shelf_catalog_page.dart:41)，约 43–49、95–141、223–227 行）。
- **恢复目标：** 首页回调重新加载当前推荐；详情页回调调用绑定原 `novelId` 的 `load()`；两种阅读器回调调用无参数 `loadChapter()`，其 cubit 的 `initialAid`/`initialCid` 已在发起请求时更新为当前章节；搜索第一页沿用原输入，输入编辑会先清除错误并使旧请求按钮失效，后续页只对当前提交的关键词/类型继续；目录恢复使用原 mode/category/rank 与错误页标志。`BiliRecoveryButton` 还会在返回后检查 mounted、active source、revision 与原错误对象身份。
- **上次两项修正：** [bili_site_dom.dart](D:/Projects/LiteTale/lib/utils/bili_site_dom.dart:125) 先识别挑战再检查 readyState/正文根节点；[bili_browser.dart](D:/Projects/LiteTale/lib/services/bili_browser.dart:107) 将文档别名收窄到目录 path 和指定两个 `www` 主机，普通文档键保留实际主机。复核通过。

## 桥复核与未验证

桥复核：仅只读查看本地源码；未运行测试、构建、网站请求或模拟器命令，也未读取账号、Cookie 或令牌。本报告确认的是控制流与已布线的回调，不是运行时通过证明。未验证设备端导航、Flutter 状态发射时序、主机变更通知和页面视觉；这些由主代理测试与设备验收。
