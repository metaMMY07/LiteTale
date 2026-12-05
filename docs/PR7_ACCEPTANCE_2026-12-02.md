# PR #7 验收（2026-12-02）

> 此为旧 head `97c507c` 的历史记录。更新提交 `6fe4b76` 已修复下列三项意见，后续结论见 [PR7_REVIEW_UPDATE_2026-12-02.md](PR7_REVIEW_UPDATE_2026-12-02.md)；详情控件闪烁仍未包含在更新中。

验收对象：<https://github.com/metaMMY07/LiteTale/pull/7>，作者 KellenGO，head `97c507cae7d218cb931ba2dd37f975ecb88b013b`，base `c644d93c6e92ecd81d270ff21b82eee65a65392c`。结束检查时 PR 仍为 open / unmerged，head 未变化。未向 GitHub 发布评论、审查或合并操作。

结论：暂不建议直接合并。已复现两项缓存功能缺陷，缓存页也未遵守此前去除卡片内长说明的布局约定。用户录屏中的详情控件闪烁可确认，但相关占位/挂载逻辑在本 PR 的基线中已存在，不作为本 PR 新引入的回归。

## 1. P1：可选缓存写入失败阻断成功的联网加载

位置：PR head `lib/sources/source_api.dart:750`，同类路径还包括章节 `:938`、`lib/services/reader_images.dart` 的写盘调用。

成功取得并校验详情后，代码直接等待 `store.writeDetail`，没有隔离缓存 I/O 错误。磁盘满、缓存目录不可写等情况会使本来有效的联网内容转入 `NovelInfoError`。章节和图片同样把可选持久化放在返回在线结果的关键路径。

新增隔离复现：模拟缓存 details 目录不可写，假书源正常返回完整目录，调用生产 `NovelInfoCubit.load()`；预期 `NovelInfoLoaded`，实际 `NovelInfoError`。应将缓存失败降级处理，让在线结果仍可用，并处理无需等待的缓存写入/最近阅读更新产生的异步错误。

日志：`build/qa/latest-pr-review-20261202/disk-write-failure-reproduction.log`。

## 2. P2：规则替换后磁盘目录越过 revision 隔离

位置：PR head `lib/sources/source_api.dart:80`–`:86`。

规则源磁盘 scope 仅由 `baseUrl.origin` 构成。替换同域规则时 `RuleSourceRegistry.revision` 已变化，内存缓存按新代数失效，但磁盘仍使用同一 scope。`loadBookDetail(reuse: true)` 会复活上一规则版本的目录；被书架保护的详情不会按 7 天 TTL 过期，使修订后的目录/章节规则可能长期无法应用。

新增隔离复现：安装规则 v1 并缓存 3 章；同 ID/同域替换为 v2，确认 readerSessionGeneration 变化，新适配器返回 4 章。再次读取详情，预期 4 章，实际仍是磁盘旧结果 3 章。应使用可跨重启保持的规则定义版本/指纹隔离详情、正文及图片，或在规则替换时正确失效相应缓存。

日志：`build/qa/latest-pr-review-20261202/rule-revision-reproduction.log`。

## 3. P2：缓存管理页重加长说明，破坏之前统一的行式布局

位置：PR head `lib/settings/source_settings_page.dart:126` 及 `:153`、`:161`、`:209`、`:218`。

每行同时放标题、长说明和右侧容量。录屏约 100 秒处，正文缓存、全量清理、保护策略等说明换行数不同，行高与文字密度不一致；这也违背此前去掉卡片说明文字的要求。未观察到可据此断言的 RenderFlex 溢出，此项为实际产品布局问题。

建议保留分组与统一行高，将数量与容量压缩成一条右侧状态；“保留账号/离线书籍”等长说明移到清除确认弹窗或统一页脚。

## 录屏中详情页闪烁的归因与边界

媒体：`D:/Tencent Files/3062278642/nt_qq/nt_data/Video/2026-12/Ori/e9b5bd58852b19fc1cc81ad3508ca86a.mp4`，约 104.735 秒。关键帧：约 80.812 秒，右上玻璃和收藏圆钮尚无图标；约 81 秒图标出现。

PR head `lib/widgets/apple_glass_chrome.dart:563` 使用空的玻璃底座作为 Actions 挂载占位，`:229` 将按钮占位图文置为 opacity 0；`_AppleChrome` 在原生视图 ready 后替换占位。详情 actions 还需等 `NovelInfoLoaded` 才创建，而 Cubit 即使命中详情缓存，仍要等待可选历史读取才发出 Loaded。缓存命中与原生视图挂载是两段过程，命中缓存不会自动消除占位到图标的变化。这与录屏现象吻合；没有本轮 UIKit 事件追踪，不能声称已实机证明完整时序。

应单独处理完整占位/原生 ready 的显示交接及首帧挂载时机，保留书封 Hero 和既有侧滑动画。该 PR 不包含解决此问题的修改。作者描述的真机 IPA 还来自较早基线，不等于当前 head 的实体验收。

## 验证与工作区

- 在隔离 worktree `C:/Users/30622/AppData/Local/Temp/litetale-pr7-review-20261202` 检出固定 head；未把 PR 代码叠入正在开发的主工作区。
- 原版 `source_cache_store_test.dart` + `reader_chapter_prefetch_test.dart`：**14 项通过**，日志 `build/qa/latest-pr-review-20261202/pr-tests.log`。
- 两项补充复现均失败且验证了上述缺陷；测试仅添加在隔离 worktree，补丁保存为 `build/qa/latest-pr-review-20261202/review-reproductions.patch`。
- 录屏抽帧位于同一 QA 目录的 `reference-contact.png` 和 `detail-cache-contact.png`。未连接实体 iOS / Android，未进行本轮封装。
- 主工作区分支/HEAD/真实暂存区保持原状；本轮仅追加验收文档与 QA 资料。
